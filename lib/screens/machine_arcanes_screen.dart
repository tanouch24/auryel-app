import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/machine_echange_sheet.dart';
import '../widgets/salle_commun.dart';

/// La Machine des Arcanes : le rituel gratuit du jour.
///
/// On tire le manche (ou on touche « Tirer »), trois rouleaux de cartes
/// défilent puis s'arrêtent l'un après l'autre sur les arcanes choisis par
/// le serveur, un message du jour s'affiche (et des jetons, s'il en reste). Un
/// seul tirage par jour : le serveur décide et rejouer l'appel après une
/// coupure renvoie le MÊME tirage (`dejaJoue`), d'où les nouveaux essais
/// sans risque de double gain.
class MachineArcanesScreen extends StatefulWidget {
  const MachineArcanesScreen({
    super.key,
    required this.chargerEtat,
    required this.onTirer,
    required this.onEchanger,
    this.onSuite,
    this.dureeRouleau = const Duration(milliseconds: 1400),
    this.decalageArret = const Duration(milliseconds: 600),
    this.retryDelays = const [Duration(seconds: 1), Duration(seconds: 3)],
    this.sons = true,
  });

  /// Solde, tirage du jour éventuel et échanges proposés.
  final Future<MachineEtat> Function() chargerEtat;

  /// Tirage côté serveur : renvoie le résultat, ou lève en cas d'échec.
  final Future<MachineResultat> Function() onTirer;

  /// Échange de jetons (`choix`, référence d'idempotence) : utilisé par la
  /// feuille d'échange.
  final Future<MachineEchangeResultat> Function(String choix, String ref)
  onEchanger;

  /// Après un échange réussi, le bouton de suite (« reponse » : la
  /// consultation, « tirage » : les tirages). L'écran se ferme d'abord.
  final void Function(String choix)? onSuite;

  /// Durée minimale du défilement, même si la réponse arrive avant.
  final Duration dureeRouleau;

  /// Écart entre l'arrêt de deux rouleaux.
  final Duration decalageArret;

  /// Pauses avant chaque nouvel essai après une coupure réseau.
  final List<Duration> retryDelays;

  /// `false` : aucun lecteur audio créé (tests).
  final bool sons;

  @override
  State<MachineArcanesScreen> createState() => _MachineArcanesScreenState();
}

enum _Phase { chargement, erreurChargement, pret, tirage, erreur, fait }

/// Un rouleau : sa position dans la bande de cartes (en cartes), et la carte
/// sur laquelle il doit s'arrêter.
class _Rouleau {
  double pos = 0;
  bool defile = false;
  double debutDefile = 0;

  /// Index de la bande où se trouve la carte d'arrêt ([carte], ou un dos si
  /// `null`).
  int? cible;
  String? carte;
  bool pose = false;
  AnimationController? arret;
}

/// Retour avec un léger rebond (environ 3 % de la distance parcourue).
class _RetourDoux extends Curve {
  const _RetourDoux();

  static const double _c1 = 0.9;
  static const double _c3 = _c1 + 1;

  /// Pente à l'origine : sert à raccorder la vitesse du défilement.
  static const double pente = 3 * _c3 - 2 * _c1;

  @override
  double transformInternal(double t) {
    final u = t - 1;
    return 1 + _c3 * u * u * u + _c1 * u * u;
  }
}

class _MachineArcanesScreenState extends State<MachineArcanesScreen>
    with TickerProviderStateMixin {
  static const String _prefSon = 'machine_arcanes_son';
  static const double _course = 150;
  static const double _rayonBoule = 23;
  static const double _ratioCarte = 215 / 379;

  /// Vitesse du défilement, en cartes par seconde.
  static const double _vitesse = 11;

  final List<_Rouleau> _rouleaux = List.generate(3, (_) => _Rouleau());
  late final Ticker _ticker = createTicker(_tick);
  Duration _dernierTick = Duration.zero;

  late final AnimationController _manche = AnimationController.unbounded(
    vsync: this,
  );
  bool _mancheArme = false;

  /// Battement des ampoules du caisson (un pas toutes les 160 ms).
  final ValueNotifier<int> _feu = ValueNotifier<int>(0);
  Timer? _chenillard;
  bool _reduit = false;
  bool _feteLancee = false;
  int _finFete = 0;

  _Phase _phase = _Phase.chargement;
  MachineEtat? _etat;
  int _jetons = 0;
  int _bonusSerie = 0;
  MachineTirage? _tirage;
  bool _tirageNeuf = false;
  String? _erreur;

  /// Posé dès le déclenchement : un seul appel, quoi qu'on touche ensuite.
  bool _verrou = false;

  bool _sonActif = true;
  _Sons? _sons;
  bool _imagesPrechargees = false;

  bool get _peutTirer =>
      !_verrou && (_phase == _Phase.pret || _phase == _Phase.erreur);

  @override
  void initState() {
    super.initState();
    _chenillard = Timer.periodic(const Duration(milliseconds: 160), (_) {
      if (!_reduit) _feu.value++;
    });
    if (widget.sons) {
      _sons = _Sons();
      _lirePreferenceSon();
    }
    _charger();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_imagesPrechargees) return;
    _imagesPrechargees = true;
    // Faces et dos en mémoire avant le premier défilement : aucun
    // clignotement pendant que les cartes passent.
    for (final a in kTarotMajorArcana) {
      precacheImage(AssetImage(a.assetPath), context, onError: (_, _) {});
    }
    precacheImage(const AssetImage(_Carte.dos), context, onError: (_, _) {});
  }

  @override
  void dispose() {
    _chenillard?.cancel();
    _feu.dispose();
    _ticker.dispose();
    _manche.dispose();
    for (final r in _rouleaux) {
      r.arret?.dispose();
    }
    _sons?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Préférence « son »
  // ---------------------------------------------------------------------------

  Future<void> _lirePreferenceSon() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final actif = prefs.getBool(_prefSon);
      if (actif != null && mounted) setState(() => _sonActif = actif);
    } catch (_) {
      // Stockage indisponible : le son reste actif.
    }
  }

  Future<void> _basculerSon() async {
    setState(() => _sonActif = !_sonActif);
    if (!widget.sons) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefSon, _sonActif);
    } catch (_) {}
  }

  void _jouer(String nom) {
    if (_sonActif) _sons?.jouer(nom);
  }

  // ---------------------------------------------------------------------------
  // Chargement
  // ---------------------------------------------------------------------------

  Future<void> _charger() async {
    setState(() {
      _phase = _Phase.chargement;
      _erreur = null;
    });
    try {
      final etat = await widget.chargerEtat();
      if (!mounted) return;
      if (!etat.disponible) {
        _fermer();
        return;
      }
      final t = etat.tirageDuJour;
      setState(() {
        _etat = etat;
        _jetons = etat.jetons;
        if (t != null) {
          _tirage = t;
          _tirageNeuf = false;
          _poser(t.cartes);
          _phase = _Phase.fait;
        } else {
          _phase = _Phase.pret;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403) {
        _fermer();
        return;
      }
      setState(() {
        _phase = _Phase.erreurChargement;
        _erreur = _texteErreur(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.erreurChargement;
        _erreur = _connexionPerdue;
      });
    }
  }

  static const String _connexionPerdue =
      "Connexion perdue. Ton tirage t'attend.";

  String _texteErreur(ApiException e) => e.statusCode == 503
      ? "La Machine des Arcanes se repose un instant. Ton tirage t'attend."
      : _connexionPerdue;

  void _fermer() {
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  // ---------------------------------------------------------------------------
  // Tirage
  // ---------------------------------------------------------------------------

  Future<void> _tirer() async {
    if (!_peutTirer) return;
    _verrou = true;
    HapticFeedback.mediumImpact();
    _jouer('manche');
    final reduit = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _phase = _Phase.tirage;
      _erreur = null;
    });
    if (!reduit) {
      _lancerRouleaux();
      if (!_mancheArme) _mancheSeul();
    }
    final minuteur = reduit
        ? Future<void>.value()
        : Future<void>.delayed(widget.dureeRouleau);

    MachineResultat? resultat;
    Object? echec;
    try {
      resultat = await _tirerAvecReprise();
    } catch (e) {
      echec = e;
    }
    await minuteur;
    if (!mounted) return;

    if (echec is ApiException && echec.statusCode == 403) {
      _ticker.stop();
      _fermer();
      return;
    }
    if (resultat == null) {
      if (reduit) {
        setState(() => _poser(const [null, null, null]));
      } else {
        await _arreterTous(const [null, null, null], clic: false);
      }
      if (!mounted) return;
      setState(() {
        _phase = _Phase.erreur;
        _erreur = echec is ApiException
            ? _texteErreur(echec)
            : _connexionPerdue;
        _verrou = false;
      });
      return;
    }

    final tirage = resultat.tirage;
    if (reduit) {
      setState(() => _poser(tirage.cartes));
    } else {
      await _arreterTous(tirage.cartes);
    }
    if (!mounted) return;
    setState(() {
      _tirage = tirage;
      _tirageNeuf = true;
      _jetons = resultat!.jetons;
      _bonusSerie = resultat.bonusSerie;
      _phase = _Phase.fait;
    });
    if (tirage.gain > 0 || _bonusSerie > 0) _jouer('gain');
    _annoncer(tirage);
  }

  /// Tirage serveur, rejoué après une coupure (jamais après une réponse
  /// d'erreur du serveur). Sans risque : le serveur renvoie le même tirage.
  Future<MachineResultat> _tirerAvecReprise() async {
    for (var essai = 0; ; essai++) {
      try {
        return await widget.onTirer();
      } on ApiException {
        rethrow;
      } catch (_) {
        if (essai >= widget.retryDelays.length || !mounted) rethrow;
        await Future<void>.delayed(widget.retryDelays[essai]);
        if (!mounted) rethrow;
      }
    }
  }

  void _annoncer(MachineTirage t) {
    final noms = t.cartes.map(_nomCarte).where((n) => n.isNotEmpty);
    final gain = t.gain > 0 ? _libelleGain(t.gain) : _jetonsDejaGagnes;
    final serie = _bonusSerie > 0 ? ' ${_libelleSerie(_bonusSerie)}.' : '';
    final texte = '${noms.join(', ')}. $gain.$serie ${t.message}';
    SemanticsService.sendAnnouncement(
      View.of(context),
      texte,
      TextDirection.ltr,
    ).catchError((Object _) {});
  }

  // ---------------------------------------------------------------------------
  // Rouleaux
  // ---------------------------------------------------------------------------

  void _lancerRouleaux() {
    final maintenant = _ticker.isActive
        ? _dernierTick.inMicroseconds / 1e6
        : 0.0;
    for (final r in _rouleaux) {
      r.arret?.stop();
      r
        ..defile = true
        ..pose = false
        ..cible = null
        ..carte = null
        ..debutDefile = maintenant;
    }
    if (!_ticker.isActive) {
      _dernierTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration ecoule) {
    final dt = (ecoule - _dernierTick).inMicroseconds / 1e6;
    _dernierTick = ecoule;
    final t = ecoule.inMicroseconds / 1e6;
    var actif = false;
    for (final r in _rouleaux) {
      if (!r.defile) continue;
      actif = true;
      // Démarrage progressif sur 0,3 s : le rouleau « prend » son élan.
      final elan = ((t - r.debutDefile) / 0.3).clamp(0.15, 1.0);
      r.pos += dt * _vitesse * elan;
    }
    if (!actif) {
      _ticker.stop();
      return;
    }
    setState(() {});
  }

  /// Arrête les trois rouleaux l'un après l'autre ; se termine quand le
  /// dernier est posé.
  Future<void> _arreterTous(List<String?> cartes, {bool clic = true}) async {
    final arrets = <Future<void>>[];
    for (var i = 0; i < 3; i++) {
      if (i > 0) await Future<void>.delayed(widget.decalageArret);
      if (!mounted) return;
      arrets.add(_arreterRouleau(i, cartes[i], clic: clic));
    }
    await Future.wait(arrets);
  }

  Future<void> _arreterRouleau(int i, String? carte, {required bool clic}) {
    final r = _rouleaux[i];
    final depart = r.pos;
    var cible = depart.floor() + 3;
    // Les dos occupent les index pairs de la bande.
    if (carte == null && cible.isOdd) cible++;
    final distance = cible - depart;
    r
      ..defile = false
      ..cible = cible
      ..carte = carte;
    final ms = (distance * _RetourDoux.pente / _vitesse * 1000).round().clamp(
      350,
      1600,
    );
    final ctl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ms),
    );
    r.arret?.dispose();
    r.arret = ctl;
    const courbe = _RetourDoux();
    var touche = false;
    ctl.addListener(() {
      final v = courbe.transform(ctl.value);
      setState(() => r.pos = depart + distance * v);
      if (!touche && v >= 1) {
        // La carte touche la ligne : déclic.
        touche = true;
        if (clic) {
          HapticFeedback.selectionClick();
          _jouer('arret');
        }
      }
    });
    return ctl.forward().orCancel.then((_) {
      if (!mounted) return;
      setState(() {
        r
          ..pos = cible.toDouble()
          ..pose = carte != null;
      });
    }, onError: (Object _) {});
  }

  /// Pose directe, sans animation (tirage déjà fait, animations réduites).
  void _poser(List<String?> cartes) {
    for (var i = 0; i < 3; i++) {
      final r = _rouleaux[i];
      r.arret?.stop();
      var cible = r.pos.round();
      if (cartes[i] == null && cible.isOdd) cible++;
      r
        ..defile = false
        ..pos = cible.toDouble()
        ..cible = cible
        ..carte = cartes[i]
        ..pose = cartes[i] != null;
    }
  }

  /// Carte à l'index [index] de la bande du rouleau [r] : un dos sur les
  /// index pairs, une face sur les impairs, la carte tirée sur la cible.
  String? _carteA(int r, int index) {
    final ro = _rouleaux[r];
    if (ro.cible == index) return ro.carte;
    if (index.isEven) return null;
    final n = kTarotMajorArcana.length;
    return kTarotMajorArcana[((index * 7 + r * 5 + 3) % n + n) % n].key;
  }

  // ---------------------------------------------------------------------------
  // Manche
  // ---------------------------------------------------------------------------

  bool get _mancheActif => _peutTirer;

  void _mancheDebut(DragStartDetails _) {
    _manche.stop();
    _mancheArme = false;
  }

  void _mancheGlisse(DragUpdateDetails d) {
    final t = (_manche.value + d.delta.dy / _course).clamp(0.0, 1.0);
    _manche.value = t;
    final arme = t >= 0.5;
    if (arme != _mancheArme) {
      _mancheArme = arme;
      // Petit cran sous le doigt : au-delà, le tirage partira.
      if (arme) HapticFeedback.selectionClick();
    }
  }

  void _mancheFin(DragEndDetails _) {
    final tire = _mancheArme;
    _relacherManche();
    if (tire) _tirer();
    _mancheArme = false;
  }

  /// Geste interrompu (appel entrant, geste système...) : on relâche sans
  /// rien tirer.
  void _mancheAnnule() {
    _mancheArme = false;
    _relacherManche();
  }

  void _relacherManche() {
    _manche.animateTo(
      0,
      duration: const Duration(milliseconds: 620),
      curve: Curves.easeOutBack,
    );
  }

  /// Touche « Tirer » : le manche descend tout seul puis remonte.
  void _mancheSeul() {
    _manche
        .animateTo(
          1,
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeIn,
        )
        .then((_) {
          if (mounted) _relacherManche();
        });
  }

  // ---------------------------------------------------------------------------
  // Échange (feuille branchée par la suite, avec `widget.onEchanger`)
  // ---------------------------------------------------------------------------

  /// Ouvre la feuille d'échange. Elle reçoit `widget.onEchanger` et
  /// `_etat!.echanges`, puis rend la main à [_apresEchange].
  Future<void> _ouvrirEchange() async {
    final etat = _etat;
    if (etat == null || etat.echanges.isEmpty) return;
    var etatObsolete = false;
    await montrerMachineEchange(
      context,
      jetons: _jetons,
      offres: etat.echanges,
      retryDelays: widget.retryDelays,
      onSuite: widget.onSuite == null
          ? null
          : (choix) {
              _fermer();
              widget.onSuite?.call(choix);
            },
      onEtatObsolete: () => etatObsolete = true,
      // Le solde de l'écran suit chaque échange réussi, feuille ouverte.
      onEchanger: (choix, ref) async {
        final r = await widget.onEchanger(choix, ref);
        _apresEchange(r);
        return r;
      },
    );
    // Premium : les offres ont changé côté serveur, on relit l'état.
    if (etatObsolete) await _relireEtat();
  }

  /// Relecture discrète de l'état (solde, offres) : aucun écran de chargement,
  /// une erreur garde l'état connu.
  Future<void> _relireEtat() async {
    try {
      final etat = await widget.chargerEtat();
      if (!mounted) return;
      setState(() {
        _etat = etat;
        _jetons = etat.jetons;
      });
    } catch (_) {}
  }

  /// Nouveau solde après un échange réussi.
  void _apresEchange(MachineEchangeResultat r) {
    if (!mounted) return;
    setState(() => _jetons = r.jetons);
  }

  // ---------------------------------------------------------------------------
  // Textes
  // ---------------------------------------------------------------------------

  static String _nomCarte(String? cle) {
    if (cle == null) return '';
    for (final a in kTarotMajorArcana) {
      if (a.key == cle) return a.name;
    }
    return '';
  }

  /// Texte pour le lecteur d'écran : une espace après chaque fin de phrase
  /// collée à la suivante, et les sauts de ligne en espaces.
  static String _lisible(String m) => m
      .replaceAllMapped(RegExp(r'([.!?…»])(?=[A-ZÀ-ÖØ-Þ«])'), (x) => '${x[1]} ')
      .replaceAll(RegExp(r'\s*\n+\s*'), ' ')
      .trim();

  static String _libelleGain(int n) => '+$n jeton${n > 1 ? 's' : ''}';

  static const _jetonsDejaGagnes = 'Tes jetons du jour sont déjà gagnés';

  static String _libelleSerie(int n) =>
      'Série de 7 jours : +$n jeton${n > 1 ? 's' : ''}';

  static String _libelleSolde(int n) => '$n jeton${n > 1 ? 's' : ''}';

  static String _titreFigure(String figure) => switch (figure) {
    'triple' => "Les trois arcanes s'alignent",
    'paire' => 'Deux arcanes se répondent',
    _ => 'Trois arcanes pour ta journée',
  };

  String get _libelleBouton => switch (_phase) {
    _Phase.tirage => 'Les arcanes tournent…',
    _Phase.erreur || _Phase.erreurChargement => 'Réessayer',
    _Phase.fait => 'À demain',
    _ => 'Tirer',
  };

  // ---------------------------------------------------------------------------
  // Construction
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final reduit = MediaQuery.disableAnimationsOf(context);
    _reduit = reduit;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            // Halo violet derrière la machine.
            Positioned(
              left: -80,
              right: -80,
              top: 40,
              height: 520,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        AuryelColors.haloViolet.withValues(alpha: 0.55),
                        AuryelColors.haloViolet.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  _entete(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      child: Column(
                        children: [
                          Text(
                            "Chaque jour, trois arcanes t'apportent un "
                            'message.',
                            textAlign: TextAlign.center,
                            style: AuryelText.bodySecondary(),
                          ),
                          const SizedBox(height: 12),
                          _machine(),
                          const SizedBox(height: 14),
                          _zoneResultat(reduit),
                          const SizedBox(height: 12),
                          (_phase == _Phase.fait && _tirage != null
                                  ? SalleSortie.dansLeSalon(
                                      context,
                                      'Les arcanes du jour : '
                                      '« ${_tirage!.message} »',
                                    )
                                  : null) ??
                              _bouton(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Retour',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: AuryelColors.textMuted,
            ),
          ),
          Expanded(
            child: Text(
              'La Machine des Arcanes',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AuryelText.displaySerif(
                fontSize: 27,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
          IconButton(
            key: const Key('machine-son'),
            tooltip: _sonActif ? 'Couper le son' : 'Remettre le son',
            onPressed: _basculerSon,
            icon: Icon(
              _sonActif ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              size: 22,
              color: _sonActif ? AuryelColors.gold : AuryelColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _machine() {
    return LayoutBuilder(
      builder: (context, c) {
        const largeurManche = 60.0;
        // Bande dorée du caisson, où courent les ampoules.
        const piste = 15.0;
        const marge = 10.0;
        const entreRouleaux = 6.0;
        final largeurCaisson = c.maxWidth - largeurManche;
        final largeurRouleau =
            (largeurCaisson - 2 * piste - 2 * marge - 2 * entreRouleaux) / 3;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: largeurCaisson,
              child: _caisson(largeurRouleau, piste, marge, entreRouleaux),
            ),
            // Le manche est fixé au flanc du caisson, à hauteur des rouleaux.
            SizedBox(
              width: largeurManche,
              child: Padding(
                padding: const EdgeInsets.only(top: 56),
                child: _mancheWidget(),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Le caisson de la machine : corps doré bordé d'ampoules, fronton
  /// lumineux, vitre des rouleaux et bac à jetons.
  Widget _caisson(
    double largeurRouleau,
    double piste,
    double marge,
    double entre,
  ) {
    final hauteurCarte = largeurRouleau / _ratioCarte;
    final hauteurFenetre = hauteurCarte * 1.16;
    const rayons = BorderRadius.vertical(
      top: Radius.circular(46),
      bottom: Radius.circular(24),
    );
    const rayonsInterieurs = BorderRadius.vertical(
      top: Radius.circular(32),
      bottom: Radius.circular(12),
    );
    // Les ampoules font la fête quand un tirage neuf vient de se poser.
    if (!_feteLancee &&
        _phase == _Phase.fait &&
        _tirageNeuf &&
        _rouleaux.every((r) => r.pose)) {
      _feteLancee = true;
      _finFete = _feu.value + 20;
    }
    return Stack(
      fit: StackFit.passthrough,
      children: [
        RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: rayons,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF6E3A6),
                  AuryelColors.gold,
                  Color(0xFF8A6A2A),
                  AuryelColors.gold,
                  Color(0xFF6E531E),
                ],
                stops: [0, 0.28, 0.55, 0.8, 1],
              ),
              border: Border.all(color: const Color(0xFF5A4318), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AuryelColors.haloViolet.withValues(alpha: 0.55),
                  blurRadius: 40,
                  spreadRadius: 2,
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 20,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.all(piste),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: rayonsInterieurs,
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF241637), Color(0xFF150E1F)],
                  ),
                  border: Border.all(
                    color: const Color(0xFF5A4318),
                    width: 1.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: rayonsInterieurs,
                  child: Column(
                    children: [
                      _fronton(),
                      const SizedBox(height: 10),
                      _vitrine(
                        largeurRouleau,
                        marge,
                        entre,
                        hauteurCarte,
                        hauteurFenetre,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        child: _solde(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _AmpoulesDessin(
                  feu: _feu,
                  enJeu: _phase == _Phase.tirage,
                  finFete: _finFete,
                  fige: _reduit,
                  feteFigee: _feteLancee,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Le fronton lumineux, en haut du caisson.
  Widget _fronton() {
    const lueur = Color(0xFFFFF1C8);
    return ExcludeSemantics(
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF6A44D0), Color(0xFF341F78), Color(0xFF1C1146)],
          ),
          border: Border(
            bottom: BorderSide(color: AuryelColors.gold, width: 2),
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_awesome_rounded, size: 18, color: lueur),
              const SizedBox(width: 10),
              Text(
                'ARCANES',
                style:
                    AuryelText.displaySerif(
                      fontSize: 27,
                      weight: 700,
                      color: lueur,
                      letterSpacing: 6,
                    ).copyWith(
                      shadows: const [
                        Shadow(color: Color(0xFFFFB84D), blurRadius: 16),
                        Shadow(color: AuryelColors.gold, blurRadius: 5),
                      ],
                    ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.auto_awesome_rounded, size: 18, color: lueur),
            ],
          ),
        ),
      ),
    );
  }

  /// La vitre chromée derrière laquelle tournent les trois rouleaux.
  Widget _vitrine(
    double largeurRouleau,
    double marge,
    double entre,
    double hauteurCarte,
    double hauteurFenetre,
  ) {
    const bord = 8.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Cadre chromé et fond noir de la vitre.
        Positioned(
          left: 3,
          right: 3,
          top: 0,
          height: hauteurFenetre + 2 * bord,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFF5F7FA),
                  Color(0xFF8E96A3),
                  Color(0xFFE9EDF2),
                  Color(0xFF59606B),
                ],
                stops: [0, 0.35, 0.6, 1],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF07050B),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(marge, bord, marge, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) SizedBox(width: entre),
                SizedBox(
                  width: largeurRouleau,
                  child: _rouleau(i, hauteurCarte, hauteurFenetre),
                ),
              ],
            ],
          ),
        ),
        // Reflet de la vitre.
        Positioned(
          left: marge,
          right: marge,
          top: bord,
          height: hauteurFenetre,
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0x24FFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x12FFFFFF),
                  ],
                  stops: [0, 0.32, 0.8, 1],
                ),
              ),
            ),
          ),
        ),
        // Ligne d'arrêt, et ses repères d'or de part et d'autre.
        Positioned(
          left: marge,
          right: marge,
          top: bord + hauteurFenetre / 2 - 1,
          child: IgnorePointer(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                color: AuryelColors.goldLight.withValues(alpha: 0.5),
                boxShadow: [
                  BoxShadow(
                    color: AuryelColors.gold.withValues(alpha: 0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 1,
          top: bord + hauteurFenetre / 2 - 7,
          child: const _Repere(versLaDroite: true),
        ),
        Positioned(
          right: 1,
          top: bord + hauteurFenetre / 2 - 7,
          child: const _Repere(versLaDroite: false),
        ),
      ],
    );
  }

  Widget _rouleau(int i, double hauteurCarte, double hauteurFenetre) {
    final r = _rouleaux[i];
    final pas = hauteurCarte + 12;
    final base = r.pos.floor();
    final cartes = <Widget>[];
    for (var k = base - 1; k <= base + 2; k++) {
      final y = hauteurFenetre / 2 - hauteurCarte / 2 + (r.pos - k) * pas;
      if (y > hauteurFenetre || y + hauteurCarte < 0) continue;
      cartes.add(
        Positioned(
          left: 4,
          right: 4,
          top: y,
          height: hauteurCarte,
          child: _Carte(cle: _carteA(i, k)),
        ),
      );
    }
    Widget bande = Stack(children: cartes);
    if (r.defile) {
      // Flou de vitesse vertical pendant le défilement.
      bande = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 0.01, sigmaY: 2.4),
        child: bande,
      );
    }
    final nom = r.pose ? _nomCarte(r.carte) : '';
    return KeyedSubtree(
      key: Key('machine-rouleau-$i'),
      child: Column(
        children: [
          Container(
            height: hauteurFenetre,
            decoration: BoxDecoration(
              color: AuryelColors.backgroundLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x33FFFFFF)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(child: bande),
                  // Ombres haute et basse : les cartes entrent et sortent
                  // de la fenêtre comme d'un tambour.
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xE6100C16),
                            Color(0x00100C16),
                            Color(0x00100C16),
                            Color(0xE6100C16),
                          ],
                          stops: [0, 0.2, 0.8, 1],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: AnimatedOpacity(
              opacity: nom.isEmpty ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: nom.isEmpty
                  ? const SizedBox.shrink()
                  : Text(
                      nom,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(
                        fontSize: 15,
                        weight: 600,
                        color: AuryelColors.goldLight,
                        height: 1.1,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mancheWidget() {
    final actif = _mancheActif;
    const hauteur = _course + 2 * _rayonBoule + 8 + 56;
    return ExcludeSemantics(
      child: GestureDetector(
        key: const Key('machine-manche'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: actif ? _mancheDebut : null,
        onVerticalDragUpdate: actif ? _mancheGlisse : null,
        onVerticalDragEnd: actif ? _mancheFin : null,
        onVerticalDragCancel: actif ? _mancheAnnule : null,
        child: SizedBox(
          height: hauteur,
          child: AnimatedBuilder(
            animation: _manche,
            builder: (_, _) => CustomPaint(
              painter: _MancheDessin(
                t: _manche.value,
                actif: actif,
                course: _course,
                rayon: _rayonBoule,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _zoneResultat(bool reduit) {
    final t = _tirage;
    if (_phase == _Phase.chargement) {
      return const SizedBox(
        height: 40,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AuryelColors.gold,
            ),
          ),
        ),
      );
    }
    if (_erreur != null) {
      return Text(
        _erreur!,
        key: const Key('machine-erreur'),
        textAlign: TextAlign.center,
        style: AuryelText.bodyText(color: AuryelColors.textSecondary),
      );
    }
    if (_phase == _Phase.fait && t != null) {
      final duree = reduit || !_tirageNeuf
          ? Duration.zero
          : const Duration(milliseconds: 520);
      return Column(
        children: [
          Text(
            _titreFigure(t.figure).toUpperCase(),
            textAlign: TextAlign.center,
            style: AuryelText.overline(color: AuryelColors.gold),
          ),
          const SizedBox(height: 6),
          if (t.gain > 0)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: duree == Duration.zero ? 1 : 0.6, end: 1),
              duration: duree,
              curve: Curves.easeOutBack,
              builder: (_, s, child) => Transform.scale(scale: s, child: child),
              child: Text(
                _libelleGain(t.gain),
                key: const Key('machine-gain'),
                style: AuryelText.displaySerif(
                  fontSize: 38,
                  weight: 600,
                  color: AuryelColors.goldLight,
                ),
              ),
            )
          else
            Text(
              _jetonsDejaGagnes,
              key: const Key('machine-gain-pris'),
              textAlign: TextAlign.center,
              style: AuryelText.bodyText(color: AuryelColors.textSecondary),
            ),
          if (_bonusSerie > 0) ...[
            const SizedBox(height: 8),
            Text(
              _libelleSerie(_bonusSerie),
              key: const Key('machine-serie'),
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 20,
                weight: 600,
                color: AuryelColors.gold,
              ),
            ),
          ],
          const SizedBox(height: 14),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: duree == Duration.zero ? 1 : 0, end: 1),
            duration: duree * 1.4,
            curve: Curves.easeOut,
            builder: (_, o, child) => Opacity(
              opacity: o,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - o)),
                child: child,
              ),
            ),
            child: Container(
              key: const Key('machine-message'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              decoration: BoxDecoration(
                color: AuryelColors.glassSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AuryelColors.hairlineGold),
              ),
              child: Semantics(
                // Les phrases sont lues séparées, pas collées.
                label: _lisible(t.message),
                excludeSemantics: true,
                child: Text(
                  t.message,
                  textAlign: TextAlign.center,
                  style: AuryelText.quote(fontSize: 20),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Reviens demain pour ton prochain tirage',
            key: const Key('machine-statut'),
            textAlign: TextAlign.center,
            style: AuryelText.bodySecondary(),
          ),
        ],
      );
    }
    if (_phase == _Phase.pret) {
      return Text(
        'Tire le manche vers le bas, ou touche « Tirer ».',
        textAlign: TextAlign.center,
        style: AuryelText.bodySecondary(),
      );
    }
    return const SizedBox(height: 20);
  }

  Widget _bouton() {
    final enErreurChargement = _phase == _Phase.erreurChargement;
    final actif = _peutTirer || enErreurChargement;
    return Semantics(
      hint: _phase == _Phase.pret
          ? 'Lance les trois rouleaux. Les cartes et le message seront '
                'lus à leur arrêt.'
          : null,
      child: AuryelGoldButton(
        key: const Key('machine-tirer'),
        label: _libelleBouton,
        enabled: actif,
        onTap: enErreurChargement ? _charger : _tirer,
      ),
    );
  }

  /// Le bac à jetons, au pied de la machine.
  Widget _solde() {
    final peutEchanger = _etat?.echanges.isNotEmpty ?? false;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF040207), Color(0xFF1D1426)],
        ),
        border: Border.all(color: const Color(0xFF8E96A3), width: 1.5),
      ),
      child: Row(
        children: [
          const CustomPaint(size: Size(44, 38), painter: _JetonsDessin()),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tes jetons', style: AuryelText.overline()),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _libelleSolde(_jetons),
                    key: const Key('machine-solde'),
                    style: AuryelText.cardTitle(color: AuryelColors.goldLight),
                  ),
                ),
              ],
            ),
          ),
          // Sans offre du serveur, le bouton n'est pas affiché.
          if (peutEchanger)
            TextButton(
              key: const Key('machine-echanger'),
              onPressed: _ouvrirEchange,
              style: TextButton.styleFrom(
                backgroundColor: AuryelColors.gold,
                foregroundColor: const Color(0xFF2A1D05),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: AuryelColors.goldLight),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(
                'Échanger',
                style: AuryelText.body(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF2A1D05),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Une carte de la bande : face (`assets/images/tarot/<clé>.png`) ou dos.
class _Carte extends StatelessWidget {
  const _Carte({required this.cle});

  static const String dos = 'assets/images/tarot_card_back.webp';

  final String? cle;

  @override
  Widget build(BuildContext context) {
    final chemin = cle == null ? dos : 'assets/images/tarot/$cle.png';
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AuryelColors.gold.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.asset(
          chemin,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Image.asset(dos, fit: BoxFit.cover),
        ),
      ),
    );
  }
}

/// Les ampoules qui courent tout autour du caisson. Au repos elles
/// alternent doucement, pendant le tirage elles filent, et elles
/// clignotent toutes quand le tirage vient de se poser.
class _AmpoulesDessin extends CustomPainter {
  _AmpoulesDessin({
    required this.feu,
    required this.enJeu,
    required this.finFete,
    required this.fige,
    required this.feteFigee,
  }) : super(repaint: feu);

  final ValueNotifier<int> feu;
  final bool enJeu;
  final int finFete;

  /// Animations réduites : rien ne clignote.
  final bool fige;
  final bool feteFigee;

  @override
  void paint(Canvas canvas, Size size) {
    final tour = RRect.fromRectAndCorners(
      (Offset.zero & size).deflate(7.5),
      topLeft: const Radius.circular(38.5),
      topRight: const Radius.circular(38.5),
      bottomLeft: const Radius.circular(16.5),
      bottomRight: const Radius.circular(16.5),
    );
    final m = (Path()..addRRect(tour)).computeMetrics().first;
    var n = (m.length / 23).round();
    if (n.isOdd) n++;
    final tic = feu.value;
    final fete = fige ? feteFigee : tic < finFete;
    final douille = Paint()..color = const Color(0xFF3B2A10);
    final eteinte = Paint()..color = const Color(0xFF8A6A2A);
    final coeur = Paint()..color = const Color(0xFFFFF8DC);
    final halo = Paint()
      ..color = const Color(0xFFFFD27A).withValues(alpha: fete ? 0.95 : 0.75)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, fete ? 8 : 6);
    for (var i = 0; i < n; i++) {
      final p = m.getTangentForOffset(m.length * i / n)!.position;
      final bool allumee;
      if (fige) {
        allumee = fete || i.isEven;
      } else if (fete) {
        allumee = (i + tic).isEven;
      } else if (enJeu) {
        allumee = (i - tic) % 4 < 2;
      } else {
        allumee = (i + tic ~/ 3).isEven;
      }
      canvas.drawCircle(p, 4.8, douille);
      if (allumee) {
        canvas.drawCircle(p, fete ? 10 : 8.5, halo);
        canvas.drawCircle(p, 3.7, coeur);
      } else {
        canvas.drawCircle(p, 3.7, eteinte);
      }
    }
  }

  @override
  bool shouldRepaint(_AmpoulesDessin old) =>
      old.enJeu != enJeu ||
      old.finFete != finFete ||
      old.fige != fige ||
      old.feteFigee != feteFigee;
}

/// Trois jetons d'or, dans le bac.
class _JetonsDessin extends CustomPainter {
  const _JetonsDessin();

  @override
  void paint(Canvas canvas, Size size) {
    void jeton(Offset c, double r) {
      canvas.drawCircle(
        c.translate(0, 2.5),
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            c.translate(-r * 0.35, -r * 0.4),
            r * 1.5,
            const [
              Color(0xFFFFF1C8),
              AuryelColors.goldLight,
              AuryelColors.gold,
              AuryelColors.goldDark,
            ],
            const [0, 0.25, 0.6, 1],
          ),
      );
      final trait = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF7A5C22);
      canvas.drawCircle(c, r, trait);
      canvas.drawCircle(c, r * 0.7, trait);
      final etoile = Path();
      for (var k = 0; k < 8; k++) {
        final rr = k.isEven ? r * 0.46 : r * 0.15;
        final a = -math.pi / 2 + k * math.pi / 4;
        final p = c + Offset(math.cos(a), math.sin(a)) * rr;
        k == 0 ? etoile.moveTo(p.dx, p.dy) : etoile.lineTo(p.dx, p.dy);
      }
      etoile.close();
      canvas.drawPath(etoile, Paint()..color = const Color(0xFF7A5C22));
    }

    final w = size.width;
    final h = size.height;
    jeton(Offset(w * 0.28, h * 0.64), 11.5);
    jeton(Offset(w * 0.72, h * 0.66), 11.5);
    jeton(Offset(w * 0.5, h * 0.36), 12.5);
  }

  @override
  bool shouldRepaint(_JetonsDessin old) => false;
}

/// Repère triangulaire de la ligne d'arrêt.
class _Repere extends StatelessWidget {
  const _Repere({required this.versLaDroite});

  final bool versLaDroite;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(9, 14),
    painter: _RepereDessin(versLaDroite),
  );
}

class _RepereDessin extends CustomPainter {
  const _RepereDessin(this.versLaDroite);

  final bool versLaDroite;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path();
    if (versLaDroite) {
      p
        ..moveTo(0, 0)
        ..lineTo(size.width, size.height / 2)
        ..lineTo(0, size.height);
    } else {
      p
        ..moveTo(size.width, 0)
        ..lineTo(0, size.height / 2)
        ..lineTo(size.width, size.height);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = AuryelColors.goldLight);
  }

  @override
  bool shouldRepaint(_RepereDessin old) => old.versLaDroite != versLaDroite;
}

/// Le manche : un socle chromé fixé au flanc du caisson, une tige chromée
/// et une grosse boule rouge qui descend sous le doigt.
class _MancheDessin extends CustomPainter {
  const _MancheDessin({
    required this.t,
    required this.actif,
    required this.course,
    required this.rayon,
  });

  final double t;
  final bool actif;
  final double course;
  final double rayon;

  static const List<Color> _chrome = [
    Color(0xFF6C7480),
    Color(0xFFF5F7FA),
    Color(0xFFAEB6C2),
    Color(0xFF59606B),
  ];
  static const List<double> _arrets = [0, 0.3, 0.62, 1];

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2 + 3;
    final haut = rayon + 4;
    final y = haut + course * t.clamp(-0.15, 1.1);
    final pivot = Offset(cx, haut + course + 40);

    // Bras qui fixe le socle au caisson.
    final bras = Rect.fromLTRB(-2, pivot.dy - 13, cx, pivot.dy + 13);
    canvas.drawRect(
      bras,
      Paint()
        ..shader = ui.Gradient.linear(
          bras.topCenter,
          bras.bottomCenter,
          _chrome,
          _arrets,
        ),
    );

    // Socle.
    final cadre = Rect.fromCenter(center: pivot, width: 42, height: 56);
    final socle = RRect.fromRectAndRadius(cadre, const Radius.circular(12));
    canvas.drawRRect(
      socle.shift(const Offset(0, 4)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      socle,
      Paint()
        ..shader = ui.Gradient.linear(
          cadre.centerLeft,
          cadre.centerRight,
          _chrome,
          _arrets,
        ),
    );
    canvas.drawRRect(
      socle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF3E444D),
    );
    final boulon = Paint()..color = const Color(0xFF3E444D);
    for (final dx in const [-14.0, 14.0]) {
      for (final dy in const [-21.0, 21.0]) {
        canvas.drawCircle(pivot.translate(dx, dy), 2.2, boulon);
      }
    }
    // Fente d'où sort la tige.
    final pied = pivot.translate(0, -4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: pied, width: 14, height: 34),
        const Radius.circular(7),
      ),
      Paint()..color = const Color(0xFF0B0810),
    );

    // Tige chromée.
    final bout = Offset(cx, y);
    canvas.drawLine(
      pied,
      bout,
      Paint()
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2E333A),
    );
    canvas.drawLine(
      pied,
      bout,
      Paint()
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          Offset(cx - 4, 0),
          Offset(cx + 4, 0),
          _chrome,
          _arrets,
        ),
    );

    // Boule.
    if (actif) {
      canvas.drawCircle(
        bout,
        rayon + 7,
        Paint()
          ..color = const Color(0xFFFF3B45).withValues(alpha: 0.22 + 0.28 * t)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    canvas.drawCircle(
      bout.translate(0, 5),
      rayon,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(
      bout,
      rayon,
      Paint()
        ..shader = ui.Gradient.radial(
          bout.translate(-rayon * 0.35, -rayon * 0.4),
          rayon * 1.55,
          actif
              ? const [
                  Color(0xFFFFB9B9),
                  Color(0xFFF2333D),
                  Color(0xFFB3121F),
                  Color(0xFF52080F),
                ]
              : const [
                  Color(0xFFB7ADC2),
                  Color(0xFF5E5669),
                  Color(0xFF3A3345),
                  Color(0xFF221B2C),
                ],
          const [0, 0.24, 0.62, 1],
        ),
    );
    canvas.drawCircle(
      bout,
      rayon,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = actif ? const Color(0xFF52080F) : const Color(0xFF221B2C),
    );
    // Éclat de lumière sur la boule.
    canvas.drawOval(
      Rect.fromCenter(
        center: bout.translate(-rayon * 0.36, -rayon * 0.44),
        width: rayon * 0.62,
        height: rayon * 0.36,
      ),
      Paint()..color = Colors.white.withValues(alpha: actif ? 0.75 : 0.3),
    );
  }

  @override
  bool shouldRepaint(_MancheDessin old) => old.t != t || old.actif != actif;
}

/// Les trois sons de la machine (fabriqués avec ffmpeg, voir
/// `assets/sons_machine/`), joués au volume média.
class _Sons {
  _Sons() {
    for (final nom in const ['manche', 'arret', 'gain']) {
      try {
        final p = AudioPlayer();
        _lecteurs[nom] = p;
        _preparer(p);
      } catch (_) {
        // Plateforme sans audio : silence.
      }
    }
  }

  final Map<String, AudioPlayer> _lecteurs = {};

  Future<void> _preparer(AudioPlayer p) async {
    try {
      await p.setReleaseMode(ReleaseMode.stop);
      if (!kIsWeb) await p.setPlayerMode(PlayerMode.lowLatency);
      // Android : flux « média » (volume média), sans couper la musique en
      // cours. iPhone : catégorie « ambient » (se mêle à la musique de
      // l'utilisateur et respecte le bouton silencieux).
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await p.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.none,
            ),
          ),
        );
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await p.setAudioContext(
          AudioContext(
            iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> jouer(String nom) async {
    final p = _lecteurs[nom];
    if (p == null) return;
    try {
      await p.stop();
      await p.play(AssetSource('sons_machine/$nom.mp3'), volume: 0.85);
    } catch (_) {}
  }

  void dispose() {
    for (final p in _lecteurs.values) {
      p.dispose().catchError((Object _) {});
    }
  }
}
