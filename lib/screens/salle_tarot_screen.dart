import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../data/tirages_du_jour.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/machine_echange_sheet.dart';
import '../widgets/salle_commun.dart';
import 'carte_du_jour_screen.dart';
import 'consultation_screen.dart';
import 'machine_arcanes_screen.dart';
import 'salle_assise_screen.dart';

/// La Salle du Tarot : le salon aux six tables, comme sur le site. On touche
/// une table, on s'assoit, on joue ; au retour l'état est relu.
///
/// « Une carte » ouvre la Carte du jour et la machine a toujours son écran ;
/// les quatre autres jeux s'ouvrent par [ecransJeux] (clé = identifiant du
/// jeu). Une table sans écran branché affiche « Bientôt ».
class SalleTarotScreen extends StatefulWidget {
  const SalleTarotScreen({
    super.key,
    required this.chargerEtat,
    required this.onJouer,
    required this.chargerMachine,
    required this.onTirerMachine,
    required this.onEchanger,
    this.onSuite,
    this.onParler,
    this.ecransJeux,
  });

  final Future<SalleEtat> Function() chargerEtat;
  final SalleJouer onJouer;
  final Future<MachineEtat> Function() chargerMachine;
  final Future<MachineResultat> Function() onTirerMachine;
  final Future<MachineEchangeResultat> Function(String choix, String ref)
  onEchanger;

  /// Après un échange : « tirage » ou « reponse » (ouvre l'onglet utile).
  final void Function(String choix)? onSuite;

  /// « En parler à mon guide » ; par défaut, ouvre la conversation.
  final void Function(String aDire)? onParler;

  /// Écrans des jeux roue, gratter, coffre, pendule.
  final Map<String, WidgetBuilder>? ecransJeux;

  @override
  State<SalleTarotScreen> createState() => _SalleTarotScreenState();
}

/// Une table du salon : son nom et sa place sur l'image (810 × 1440).
class _Table {
  const _Table(this.id, this.nom, this.x, this.y);
  final String id;
  final String nom;
  final double x;
  final double y;
}

const List<_Table> _tables = [
  _Table('carte', 'Une carte', 250, 532),
  _Table('roue', 'La roue', 560, 532),
  _Table('coffre', 'Le coffre', 222, 738),
  _Table('gratter', 'À gratter', 586, 738),
  _Table('pendule', 'Le pendule', 182, 1062),
  _Table('machine', 'La machine', 628, 1062),
];

enum _EtatTable { aJouer, joue, bientot }

class _SalleTarotScreenState extends State<SalleTarotScreen> {
  SalleEtat? _etat;
  bool _charge = true;
  bool _erreur = false;
  bool _ferme = false;
  bool _ouverture = false;
  bool _carteTiree = false;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (_etat == null) {
      setState(() {
        _charge = true;
        _erreur = false;
      });
    }
    try {
      final e = await widget.chargerEtat();
      var carte = false;
      try {
        carte = await TiragesDuJour.fait(TiragesDuJour.carteDuJour);
      } catch (_) {
        // Sans le repère du téléphone, la table reste « À jouer ».
      }
      if (!mounted) return;
      if (!e.disponible) {
        _fermer();
        return;
      }
      setState(() {
        _etat = e;
        _carteTiree = carte;
        _charge = false;
        _erreur = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.statusCode == 403) {
        _fermer();
        return;
      }
      setState(() {
        _charge = false;
        // Une relecture ratée garde l'état déjà affiché.
        _erreur = _etat == null;
      });
    }
  }

  void _fermer() {
    if (_ferme) return;
    _ferme = true;
    Navigator.of(context).maybePop();
  }

  /// Suite d'un échange (« reponse » ou « tirage ») : la Salle se ferme,
  /// avec tout ce qui est encore ouvert au-dessus d'elle (machine, feuille),
  /// puis l'onglet demandé s'affiche. Sans cela l'onglet s'ouvrirait
  /// derrière la Salle.
  void Function(String choix)? get _suite {
    final cb = widget.onSuite;
    if (cb == null) return null;
    return (choix) {
      if (mounted) {
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          _ferme = true;
          final nav = Navigator.of(context);
          nav.popUntil((r) => r == route);
          nav.pop();
        }
      }
      cb(choix);
    };
  }

  void _parler(String aDire) {
    final cb = widget.onParler;
    if (cb != null) {
      cb(aDire);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ConsultationScreen(showBack: true, pendingContext: aDire),
      ),
    );
  }

  /// Ce qui s'ouvre quand on joue à la table [id] ; null si rien n'est
  /// encore branché.
  WidgetBuilder? _jeuDe(String id, SalleEtat etat) {
    if (id == 'carte') {
      return (_) => CarteDuJourScreen(onParler: _parler);
    }
    final WidgetBuilder ecran;
    if (id == 'machine') {
      ecran = (_) => MachineArcanesScreen(
        chargerEtat: widget.chargerMachine,
        onTirer: widget.onTirerMachine,
        onEchanger: widget.onEchanger,
        onSuite: _suite,
      );
    } else {
      final branche = widget.ecransJeux?[id];
      if (branche == null) return null;
      ecran = branche;
    }
    final jeu = etat.jeux.firstWhere(
      (j) => j.jeu == id,
      orElse: () => SalleJeu(jeu: id, joue: false),
    );
    return (_) => SalleContexte(
      jeu: jeu,
      jetons: etat.jetons,
      onJouer: widget.onJouer,
      onParler: _parler,
      child: Builder(builder: ecran),
    );
  }

  /// On s'assoit d'abord ; « Jouer » remplace la table par le jeu, et le
  /// retour du jeu ramène directement au salon.
  Future<void> _ouvrir(String id) async {
    final etat = _etat;
    if (etat == null || _ouverture) return;
    final jeu = _jeuDe(id, etat);
    if (jeu == null) return;
    _ouverture = true;
    try {
      final partie = await Navigator.of(context).push<Future<void>>(
        MaterialPageRoute<Future<void>>(
          builder: (_) => SalleAssiseScreen(
            table: id,
            onJouer: (assise) {
              if (ModalRoute.of(assise)?.isCurrent != true) return;
              final route = MaterialPageRoute<void>(builder: jeu);
              Navigator.of(assise).pushReplacement(route, result: route.popped);
            },
          ),
        ),
      );
      if (partie != null) await partie;
    } finally {
      _ouverture = false;
    }
    if (!mounted) return;
    await _charger();
  }

  Future<void> _echanger() async {
    final etat = _etat;
    if (etat == null) return;
    await montrerMachineEchange(
      context,
      jetons: etat.jetons,
      offres: etat.echanges,
      onEchanger: widget.onEchanger,
      onSuite: _suite,
      onEtatObsolete: _charger,
    );
    if (!mounted) return;
    await _charger();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: SalleFond(
        child: SafeArea(
          child: Column(
            children: [
              const SalleBarre(titre: 'La Salle du Tarot'),
              Expanded(child: _corps()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _corps() {
    final etat = _etat;
    if (etat == null && _charge) {
      return const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AuryelColors.gold,
          ),
        ),
      );
    }
    if (etat == null || _erreur) {
      return Center(
        child: Padding(
          key: const Key('salle-erreur'),
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'La Salle reste close un instant.',
                textAlign: TextAlign.center,
                style: AuryelText.displaySerif(
                  fontSize: 24,
                  weight: 600,
                  color: AuryelColors.goldLight,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Vérifie ta connexion, puis reviens frapper à la porte.',
                textAlign: TextAlign.center,
                style: AuryelText.bodySecondary(),
              ),
              const SizedBox(height: 22),
              AuryelGoldButton(label: 'Réessayer', onTap: _charger),
            ],
          ),
        ),
      );
    }
    return _salon(etat);
  }

  _EtatTable _etatTable(SalleEtat etat, String id) {
    if (id == 'carte') {
      return _carteTiree ? _EtatTable.joue : _EtatTable.aJouer;
    }
    final branche = id == 'machine' || widget.ecransJeux?[id] != null;
    if (!branche) return _EtatTable.bientot;
    final joue = etat.jeux.any((j) => j.jeu == id && j.joue);
    return joue ? _EtatTable.joue : _EtatTable.aJouer;
  }

  String _texteSerie(SalleSerie s) {
    final fin = '${s.bonus} jetons au ${s.objectif}e jour';
    if (s.jours <= 0) return 'Commence ta série — $fin';
    final j = math.min(s.jours, s.objectif);
    return 'Jour $j sur ${s.objectif} — $fin';
  }

  Widget _salon(SalleEtat etat) {
    final s = etat.serie;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          salleJetonsLibelle(etat.jetons),
                          key: const Key('salle-solde'),
                          maxLines: 1,
                          style: AuryelText.displaySerif(
                            fontSize: 22,
                            weight: 600,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (etat.echanges.isNotEmpty)
                      _BoutonEchanger(onTap: _echanger),
                  ],
                ),
              ),
              Semantics(
                label: _texteSerie(s),
                excludeSemantics: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < s.objectif; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _PerleSerie(
                          allumee: i < s.jours,
                          derniere: i == s.objectif - 1,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: FittedBox(
              child: SizedBox(
                width: 810,
                height: 1440,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Image.asset(
                        'assets/images/salle/salon-m.webp',
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                    for (final t in _tables)
                      Positioned(
                        left: t.x - 150,
                        top: t.y - 130,
                        width: 300,
                        height: 220,
                        child: _PlaceTable(
                          table: t,
                          etat: _etatTable(etat, t.id),
                          onTap: () => _ouvrir(t.id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          child: Column(
            children: [
              Text(
                _texteSerie(s),
                key: const Key('salle-serie'),
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textCream,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                etat.jetonsDuJourPris
                    ? 'Tes jetons du jour sont gagnés'
                    : 'Le premier jeu du jour t’offre des jetons',
                key: const Key('salle-info-jetons'),
                textAlign: TextAlign.center,
                style: AuryelText.bodySecondary(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// La zone à toucher d'une table : son nom et son état du jour.
class _PlaceTable extends StatelessWidget {
  const _PlaceTable({
    required this.table,
    required this.etat,
    required this.onTap,
  });

  final _Table table;
  final _EtatTable etat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (mot, couleur) = switch (etat) {
      _EtatTable.aJouer => ('À jouer', const Color(0xFF8FD6A0)),
      _EtatTable.joue => ('Jouée', AuryelColors.textMuted),
      _EtatTable.bientot => ('Bientôt', AuryelColors.textMuted),
    };
    final actif = etat != _EtatTable.bientot;
    return Semantics(
      button: true,
      enabled: actif,
      label: '${table.nom}, $mot',
      excludeSemantics: true,
      onTap: actif ? onTap : null,
      child: GestureDetector(
        key: Key('salle-jeu-${table.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: actif ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.only(top: 130),
          child: Align(
            alignment: Alignment.topCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AuryelColors.backgroundDeep.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(
                    color: AuryelColors.gold.withValues(alpha: 0.6),
                    width: 2,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      table.nom,
                      textScaler: TextScaler.noScaling,
                      style: AuryelText.displaySerif(
                        fontSize: 34,
                        weight: 600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    Text(
                      mot,
                      textScaler: TextScaler.noScaling,
                      style: AuryelText.body(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: couleur,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoutonEchanger extends StatelessWidget {
  const _BoutonEchanger({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('salle-echanger'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: AuryelColors.goldMetalGradient,
            boxShadow: [
              BoxShadow(
                color: AuryelColors.gold.withValues(alpha: 0.25),
                blurRadius: 10,
              ),
            ],
          ),
          child: Text(
            'Échanger',
            style: AuryelText.body(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AuryelColors.backgroundDeep,
            ),
          ),
        ),
      ),
    );
  }
}

/// Une perle de la série : allumée (jour joué) ou en creux ; la 7e porte
/// une petite étoile.
class _PerleSerie extends StatelessWidget {
  const _PerleSerie({required this.allumee, required this.derniere});

  final bool allumee;
  final bool derniere;

  @override
  Widget build(BuildContext context) {
    final taille = derniere ? 20.0 : 14.0;
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: allumee ? AuryelColors.goldMetalGradient : null,
        color: allumee ? null : AuryelColors.backgroundDeep,
        border: Border.all(
          color: allumee
              ? AuryelColors.goldLight
              : AuryelColors.gold.withValues(alpha: 0.5),
        ),
        boxShadow: allumee
            ? [
                BoxShadow(
                  color: AuryelColors.gold.withValues(alpha: 0.45),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
      child: derniere
          ? Icon(
              Icons.star_rounded,
              size: 12,
              color: allumee ? AuryelColors.backgroundDeep : AuryelColors.gold,
            )
          : null,
    );
  }
}
