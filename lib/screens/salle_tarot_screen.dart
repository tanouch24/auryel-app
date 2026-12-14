import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/machine_echange_sheet.dart';
import '../widgets/salle_commun.dart';
import 'machine_arcanes_screen.dart';

/// La Salle du Tarot : le hall des cinq jeux du jour. Elle montre le solde
/// de jetons, la série de 7 jours et une carte par jeu ; chaque carte ouvre
/// son écran, et l'état est relu au retour.
///
/// La Machine des Arcanes a toujours son écran ; les quatre autres jeux
/// s'ouvrent par [ecransJeux] (clé = identifiant du jeu). Un jeu sans écran
/// branché affiche « Bientôt ».
class SalleTarotScreen extends StatefulWidget {
  const SalleTarotScreen({
    super.key,
    required this.chargerEtat,
    required this.onJouer,
    required this.chargerMachine,
    required this.onTirerMachine,
    required this.onEchanger,
    this.onSuite,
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

  /// Écrans des jeux roue, gratter, coffre, pendule.
  final Map<String, WidgetBuilder>? ecransJeux;

  @override
  State<SalleTarotScreen> createState() => _SalleTarotScreenState();
}

/// Ce que chaque carte de jeu raconte.
class _Fiche {
  const _Fiche(this.nom, this.phrase);
  final String nom;
  final String phrase;
}

const Map<String, _Fiche> _fiches = {
  'machine': _Fiche(
    'La Machine des Arcanes',
    'Trois arcanes s’alignent et t’apportent un message.',
  ),
  'roue': _Fiche(
    'La Roue du Zodiaque',
    'Fais tourner la roue, un signe te parle.',
  ),
  'gratter': _Fiche(
    'Les Cartes à gratter',
    'Gratte les cartes, les arcanes cachés se dévoilent.',
  ),
  'coffre': _Fiche(
    'Le Coffre aux Arcanes',
    'Trois coffres, un seul choix, une carte pour toi.',
  ),
  'pendule': _Fiche('Le Pendule', 'Choisis un domaine, le pendule te guide.'),
};

class _SalleTarotScreenState extends State<SalleTarotScreen> {
  SalleEtat? _etat;
  bool _charge = true;
  bool _erreur = false;
  bool _ferme = false;
  bool _ouverture = false;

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
      if (!mounted) return;
      if (!e.disponible) {
        _fermer();
        return;
      }
      setState(() {
        _etat = e;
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

  Future<void> _ouvrir(String id) async {
    final etat = _etat;
    if (etat == null || _ouverture) return;
    final Widget Function(BuildContext) constructeur;
    if (id == 'machine') {
      constructeur = (_) => MachineArcanesScreen(
        chargerEtat: widget.chargerMachine,
        onTirer: widget.onTirerMachine,
        onEchanger: widget.onEchanger,
        onSuite: _suite,
      );
    } else {
      final ecran = widget.ecransJeux?[id];
      if (ecran == null) return;
      final jeu = etat.jeux.firstWhere(
        (j) => j.jeu == id,
        orElse: () => SalleJeu(jeu: id, joue: false),
      );
      constructeur = (_) => SalleContexte(
        jeu: jeu,
        jetons: etat.jetons,
        onJouer: widget.onJouer,
        child: Builder(builder: ecran),
      );
    }
    _ouverture = true;
    try {
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: constructeur));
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
    final reduit = MediaQuery.disableAnimationsOf(context);
    final ids = kSalleJeux;
    final cartes = <Widget>[
      for (var i = 0; i < ids.length; i++)
        _Apparition(
          rang: i,
          reduit: reduit,
          child: _CarteJeu(
            id: ids[i],
            fiche: _fiches[ids[i]]!,
            etat: _etatCarte(etat, ids[i]),
            vedette: i == 0,
            onTap: () => _ouvrir(ids[i]),
          ),
        ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Tresor(etat: etat, onEchanger: _echanger),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: _Filet()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'LES JEUX DU JOUR',
                  style: AuryelText.overline(color: AuryelColors.gold),
                ),
              ),
              const Expanded(child: _Filet()),
            ],
          ),
          const SizedBox(height: 14),
          cartes[0],
          const SizedBox(height: 12),
          _paire(cartes[1], cartes[2]),
          const SizedBox(height: 12),
          _paire(cartes[3], cartes[4]),
        ],
      ),
    );
  }

  Widget _paire(Widget a, Widget b) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    ),
  );

  _EtatCarte _etatCarte(SalleEtat etat, String id) {
    final branche = id == 'machine' || (widget.ecransJeux?[id] != null);
    if (!branche) return _EtatCarte.bientot;
    final joue = etat.jeux.any((j) => j.jeu == id && j.joue);
    return joue ? _EtatCarte.joue : _EtatCarte.aJouer;
  }
}

enum _EtatCarte { aJouer, joue, bientot }

/// Filet doré qui s'éteint vers les bords.
class _Filet extends StatelessWidget {
  const _Filet();

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          AuryelColors.gold.withValues(alpha: 0),
          AuryelColors.gold.withValues(alpha: 0.5),
          AuryelColors.gold.withValues(alpha: 0),
        ],
      ),
    ),
  );
}

/// Apparition douce des cartes, l'une après l'autre (rien si les
/// animations sont réduites).
class _Apparition extends StatelessWidget {
  const _Apparition({
    required this.rang,
    required this.reduit,
    required this.child,
  });

  final int rang;
  final bool reduit;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduit) return child;
    final total = 380 + rang * 90;
    final debut = (rang * 90) / total;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, v, enfant) {
        final t = Curves.easeOutCubic.transform(
          ((v - debut) / (1 - debut)).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - t)),
            child: enfant,
          ),
        );
      },
      child: child,
    );
  }
}

// ===========================================================================
// Le trésor : solde, échange, série, jetons du jour.
// ===========================================================================

class _Tresor extends StatelessWidget {
  const _Tresor({required this.etat, required this.onEchanger});

  final SalleEtat etat;
  final VoidCallback onEchanger;

  String get _texteSerie {
    final s = etat.serie;
    final fin = '${s.bonus} jetons au ${s.objectif}e jour';
    if (s.jours <= 0) return 'Commence ta série — $fin';
    final j = math.min(s.jours, s.objectif);
    return 'Jour $j sur ${s.objectif} — $fin';
  }

  @override
  Widget build(BuildContext context) {
    final s = etat.serie;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AuryelColors.haloViolet.withValues(alpha: 0.42),
            AuryelColors.surface.withValues(alpha: 0.92),
          ],
        ),
        border: Border.all(color: AuryelColors.hairlineGold),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 40,
                height: 40,
                child: CustomPaint(painter: _JetonPeintre()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TON TRÉSOR',
                      style: AuryelText.overline(color: AuryelColors.textMuted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      salleJetonsLibelle(etat.jetons),
                      key: const Key('salle-solde'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(
                        fontSize: 30,
                        weight: 600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ],
                ),
              ),
              if (etat.echanges.isNotEmpty) _BoutonEchanger(onTap: onEchanger),
            ],
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: AuryelColors.hairlineGold),
          const SizedBox(height: 14),
          Semantics(
            label: _texteSerie,
            excludeSemantics: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < s.objectif; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: _PerleSerie(
                      allumee: i < s.jours,
                      derniere: i == s.objectif - 1,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _texteSerie,
            key: const Key('salle-serie'),
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                etat.jetonsDuJourPris
                    ? Icons.check_circle_outline_rounded
                    : Icons.auto_awesome_rounded,
                size: 15,
                color: etat.jetonsDuJourPris
                    ? AuryelColors.textMuted
                    : AuryelColors.gold,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  etat.jetonsDuJourPris
                      ? 'Tes jetons du jour sont gagnés'
                      : 'Le premier jeu du jour t’offre des jetons',
                  key: const Key('salle-info-jetons'),
                  textAlign: TextAlign.center,
                  style: AuryelText.bodySecondary(),
                ),
              ),
            ],
          ),
        ],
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

/// Le jeton d'Auryel : disque doré frappé d'une étoile à huit branches.
class _JetonPeintre extends CustomPainter {
  const _JetonPeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = AuryelColors.goldMetalGradient.createShader(
          Rect.fromCircle(center: c, radius: r),
        ),
    );
    canvas.drawCircle(
      c,
      r * 0.78,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AuryelColors.goldDark,
    );
    canvas.drawPath(
      _etoile(c, r * 0.5, r * 0.2, 8),
      Paint()..color = AuryelColors.backgroundDeep.withValues(alpha: 0.75),
    );
  }

  @override
  bool shouldRepaint(_JetonPeintre oldDelegate) => false;
}

Path _etoile(Offset c, double rExt, double rInt, int branches) {
  final p = Path();
  for (var i = 0; i < branches * 2; i++) {
    final r = i.isEven ? rExt : rInt;
    final a = -math.pi / 2 + i * math.pi / branches;
    final pt = c + Offset(math.cos(a) * r, math.sin(a) * r);
    if (i == 0) {
      p.moveTo(pt.dx, pt.dy);
    } else {
      p.lineTo(pt.dx, pt.dy);
    }
  }
  return p..close();
}

// ===========================================================================
// Les cartes de jeu.
// ===========================================================================

class _CarteJeu extends StatelessWidget {
  const _CarteJeu({
    required this.id,
    required this.fiche,
    required this.etat,
    required this.vedette,
    required this.onTap,
  });

  final String id;
  final _Fiche fiche;
  final _EtatCarte etat;
  final bool vedette;
  final VoidCallback onTap;

  String get _libelleEtat => switch (etat) {
    _EtatCarte.aJouer => 'À jouer',
    _EtatCarte.joue => 'Reviens demain',
    _EtatCarte.bientot => 'Bientôt',
  };

  @override
  Widget build(BuildContext context) {
    final actif = etat != _EtatCarte.bientot;
    final dessin = _Medaillon(
      id: id,
      eteint: etat != _EtatCarte.aJouer,
      hauteur: vedette ? 112 : 96,
    );
    final nom = Text(
      fiche.nom,
      maxLines: 2,
      style: AuryelText.displaySerif(
        fontSize: vedette ? 24 : 20,
        weight: 600,
        color: AuryelColors.goldLight,
        height: 1.08,
      ),
    );
    final phrase = Text(
      fiche.phrase,
      style: AuryelText.body(
        fontSize: 13,
        color: AuryelColors.textMuted,
        height: 1.35,
      ),
    );
    final pastille = _Pastille(libelle: _libelleEtat, etat: etat);

    final contenu = vedette
        ? Row(
            children: [
              SizedBox(width: 112, child: dessin),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    nom,
                    const SizedBox(height: 6),
                    phrase,
                    const SizedBox(height: 10),
                    pastille,
                  ],
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              dessin,
              const SizedBox(height: 10),
              nom,
              const SizedBox(height: 4),
              phrase,
              const Spacer(),
              const SizedBox(height: 10),
              pastille,
            ],
          );

    return Semantics(
      button: actif,
      label: '${fiche.nom}. ${fiche.phrase} $_libelleEtat.',
      excludeSemantics: true,
      child: Opacity(
        opacity: actif ? 1 : 0.72,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key('salle-jeu-$id'),
            onTap: actif ? onTap : null,
            borderRadius: BorderRadius.circular(20),
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AuryelColors.surfaceLight, AuryelColors.surface],
                ),
                border: Border.all(
                  color: etat == _EtatCarte.aJouer
                      ? AuryelColors.gold.withValues(alpha: 0.6)
                      : AuryelColors.hairlineGold,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                  if (etat == _EtatCarte.aJouer)
                    BoxShadow(
                      color: AuryelColors.gold.withValues(alpha: 0.12),
                      blurRadius: 18,
                    ),
                ],
              ),
              child: Stack(
                children: [
                  // Reflet en relief sur l'arête du haut.
                  Positioned(
                    left: 18,
                    right: 18,
                    top: 0,
                    height: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AuryelColors.goldLight.withValues(alpha: 0),
                            AuryelColors.goldLight.withValues(alpha: 0.55),
                            AuryelColors.goldLight.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(vedette ? 14 : 12),
                    child: contenu,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pastille extends StatelessWidget {
  const _Pastille({required this.libelle, required this.etat});

  final String libelle;
  final _EtatCarte etat;

  @override
  Widget build(BuildContext context) {
    final vive = etat == _EtatCarte.aJouer;
    // Réduit plutôt que tronqué sur les cartes étroites.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: _contenu(vive),
    );
  }

  Widget _contenu(bool vive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: vive ? AuryelColors.goldMetalGradient : null,
        color: vive ? null : AuryelColors.glassSurface,
        border: vive ? null : Border.all(color: AuryelColors.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (etat) {
              _EtatCarte.aJouer => Icons.play_arrow_rounded,
              _EtatCarte.joue => Icons.nightlight_round,
              _EtatCarte.bientot => Icons.hourglass_empty_rounded,
            },
            size: 14,
            color: vive ? AuryelColors.backgroundDeep : AuryelColors.textMuted,
          ),
          const SizedBox(width: 4),
          Text(
            libelle,
            maxLines: 1,
            style: AuryelText.body(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: vive
                  ? AuryelColors.backgroundDeep
                  : AuryelColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Le médaillon de la carte : halo violet et dessin du jeu.
class _Medaillon extends StatelessWidget {
  const _Medaillon({
    required this.id,
    required this.eteint,
    required this.hauteur,
  });

  final String id;
  final bool eteint;
  final double hauteur;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: hauteur,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: RadialGradient(
          radius: 0.85,
          colors: [
            AuryelColors.haloViolet.withValues(alpha: eteint ? 0.35 : 0.7),
            AuryelColors.backgroundDeep.withValues(alpha: 0.9),
          ],
        ),
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: Opacity(
        opacity: eteint ? 0.6 : 1,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: CustomPaint(
            key: Key('salle-dessin-$id'),
            size: Size.infinite,
            painter: switch (id) {
              'machine' => const _MachinePeintre(),
              'roue' => const _RouePeintre(),
              'gratter' => const _GratterPeintre(),
              'coffre' => const _CoffrePeintre(),
              _ => const _PendulePeintre(),
            },
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Les cinq dessins.
// ===========================================================================

Paint _or(Rect r) =>
    Paint()..shader = AuryelColors.goldMetalGradient.createShader(r);

Paint _trait(double l, [Color c = AuryelColors.gold]) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = l
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = c;

/// Rectangle de dessin centré, aux proportions données.
Rect _cadre(Size s, double ratio) {
  var w = s.width;
  var h = w / ratio;
  if (h > s.height) {
    h = s.height;
    w = h * ratio;
  }
  return Rect.fromCenter(center: s.center(Offset.zero), width: w, height: h);
}

/// Une petite machine dorée : fronton étoilé, trois fenêtres d'arcanes,
/// manette à droite.
class _MachinePeintre extends CustomPainter {
  const _MachinePeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final b = _cadre(size, 1.1);
    final u = b.width / 100;
    final corps = Rect.fromLTWH(b.left + 6 * u, b.top + 26 * u, 76 * u, 60 * u);
    // Fronton en arche.
    final arche = Path()
      ..moveTo(corps.left + 4 * u, corps.top)
      ..quadraticBezierTo(
        corps.center.dx,
        b.top - 2 * u,
        corps.right - 4 * u,
        corps.top,
      )
      ..close();
    canvas.drawPath(arche, _or(b));
    canvas.drawPath(
      _etoile(Offset(corps.center.dx, corps.top - 9 * u), 6 * u, 2.4 * u, 4),
      Paint()..color = AuryelColors.backgroundDeep,
    );
    // Caisson.
    final rr = RRect.fromRectAndRadius(corps, Radius.circular(8 * u));
    canvas.drawRRect(rr, _or(b));
    canvas.drawRRect(
      rr.deflate(4 * u),
      Paint()..color = AuryelColors.backgroundDeep,
    );
    // Trois fenêtres avec leurs arcanes.
    final fw = 18 * u, fh = 28 * u;
    for (var i = 0; i < 3; i++) {
      final f = Rect.fromLTWH(
        corps.left + 10 * u + i * (fw + 3 * u),
        corps.top + 10 * u,
        fw,
        fh,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(f, Radius.circular(2.5 * u)),
        Paint()..color = AuryelColors.haloViolet,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(f, Radius.circular(2.5 * u)),
        _trait(1.1 * u, AuryelColors.goldLight),
      );
      final centre = f.center;
      if (i == 1) {
        canvas.drawPath(
          _etoile(centre, 6 * u, 2.4 * u, 5),
          Paint()..color = AuryelColors.goldLight,
        );
      } else {
        // Croissant de lune.
        canvas.drawCircle(
          centre,
          5.5 * u,
          Paint()..color = AuryelColors.goldLight,
        );
        canvas.drawCircle(
          centre + Offset(2.6 * u, -1.6 * u),
          4.8 * u,
          Paint()..color = AuryelColors.haloViolet,
        );
      }
    }
    // Fente de sortie.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          corps.left + 22 * u,
          corps.bottom - 13 * u,
          32 * u,
          4 * u,
        ),
        Radius.circular(2 * u),
      ),
      Paint()..color = AuryelColors.goldDark,
    );
    // Manette.
    final pied = Offset(corps.right + 2 * u, corps.center.dy + 6 * u);
    final haut = Offset(corps.right + 11 * u, corps.top - 2 * u);
    canvas.drawLine(pied, haut, _trait(3 * u, AuryelColors.goldDark));
    canvas.drawCircle(
      haut,
      5 * u,
      _or(Rect.fromCircle(center: haut, radius: 5 * u)),
    );
    canvas.drawCircle(
      haut + Offset(-1.6 * u, -1.6 * u),
      1.5 * u,
      Paint()..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  @override
  bool shouldRepaint(_MachinePeintre oldDelegate) => false;
}

/// La roue des douze signes : secteurs violets alternés, jante dorée,
/// rayons, moyeu et repère en haut.
class _RouePeintre extends CustomPainter {
  const _RouePeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final b = _cadre(size, 1);
    final c = b.center + Offset(0, b.height * 0.04);
    final r = b.width * 0.42;
    final disque = Rect.fromCircle(center: c, radius: r);
    for (var i = 0; i < 12; i++) {
      canvas.drawArc(
        disque,
        i * math.pi / 6,
        math.pi / 6,
        true,
        Paint()
          ..color = i.isEven
              ? AuryelColors.haloViolet
              : const Color(0xFF2A1F52),
      );
    }
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(
        c,
        c + Offset(math.cos(a), math.sin(a)) * r,
        _trait(0.9, AuryelColors.gold.withValues(alpha: 0.7)),
      );
      // Un point d'or par signe.
      final m = a + math.pi / 12;
      canvas.drawCircle(
        c + Offset(math.cos(m), math.sin(m)) * r * 0.74,
        r * 0.05,
        Paint()..color = AuryelColors.goldLight,
      );
    }
    canvas.drawCircle(c, r, _trait(r * 0.09, AuryelColors.gold));
    canvas.drawCircle(c, r * 1.04, _trait(1, AuryelColors.goldLight));
    canvas.drawCircle(c, r * 0.2, _or(disque));
    canvas.drawPath(
      _etoile(c, r * 0.13, r * 0.05, 4),
      Paint()..color = AuryelColors.backgroundDeep,
    );
    // Repère.
    final pointe = Path()
      ..moveTo(c.dx, c.dy - r * 0.86)
      ..lineTo(c.dx - r * 0.14, c.dy - r * 1.18)
      ..lineTo(c.dx + r * 0.14, c.dy - r * 1.18)
      ..close();
    canvas.drawPath(pointe, _or(disque));
  }

  @override
  bool shouldRepaint(_RouePeintre oldDelegate) => false;
}

/// Une carte dont le voile argenté est à moitié gratté : en dessous, un
/// soleil d'arcane apparaît.
class _GratterPeintre extends CustomPainter {
  const _GratterPeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final b = _cadre(size, 0.95);
    final u = b.width / 100;
    final carte = Rect.fromCenter(
      center: b.center,
      width: 58 * u,
      height: 92 * u,
    );
    final rr = RRect.fromRectAndRadius(carte, Radius.circular(6 * u));
    canvas.save();
    canvas.translate(carte.center.dx, carte.center.dy);
    canvas.rotate(-0.08);
    canvas.translate(-carte.center.dx, -carte.center.dy);
    canvas.drawRRect(rr, Paint()..color = const Color(0xFF2A1F52));
    canvas.drawRRect(rr, _trait(1.6 * u, AuryelColors.gold));
    canvas.drawRRect(rr.deflate(4 * u), _trait(0.8 * u, AuryelColors.goldDark));
    // Soleil révélé.
    final soleil = Offset(carte.center.dx, carte.top + 62 * u);
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      canvas.drawLine(
        soleil + Offset(math.cos(a), math.sin(a)) * 9 * u,
        soleil + Offset(math.cos(a), math.sin(a)) * 15 * u,
        _trait(1.3 * u, AuryelColors.goldLight),
      );
    }
    canvas.drawCircle(soleil, 7 * u, _or(carte));
    // Voile à gratter, bord haut, encore intact.
    canvas.save();
    canvas.clipRRect(rr.deflate(4 * u));
    final voile = Path()
      ..moveTo(carte.left, carte.top)
      ..lineTo(carte.right, carte.top)
      ..lineTo(carte.right, carte.top + 34 * u)
      ..quadraticBezierTo(
        carte.center.dx + 6 * u,
        carte.top + 48 * u,
        carte.center.dx - 4 * u,
        carte.top + 40 * u,
      )
      ..quadraticBezierTo(
        carte.left + 10 * u,
        carte.top + 34 * u,
        carte.left,
        carte.top + 50 * u,
      )
      ..close();
    canvas.drawPath(
      voile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD9D4E6), Color(0xFF9C95B0), Color(0xFFCFC8DE)],
        ).createShader(carte),
    );
    // Traces de grattage.
    for (var i = 0; i < 4; i++) {
      final y = carte.top + (14 + i * 7) * u;
      canvas.drawLine(
        Offset(carte.left + (10 + i * 4) * u, y + 6 * u),
        Offset(carte.left + (30 + i * 5) * u, y),
        _trait(1 * u, Colors.white.withValues(alpha: 0.55)),
      );
    }
    canvas.restore();
    canvas.restore();
    // Paillettes dorées qui s'envolent.
    final p = Paint()..color = AuryelColors.goldLight;
    canvas.drawCircle(
      Offset(carte.right + 6 * u, carte.top + 30 * u),
      1.6 * u,
      p,
    );
    canvas.drawCircle(
      Offset(carte.right + 12 * u, carte.top + 20 * u),
      1.1 * u,
      p,
    );
    canvas.drawPath(
      _etoile(
        Offset(carte.right + 10 * u, carte.top + 42 * u),
        3.4 * u,
        1.2 * u,
        4,
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(_GratterPeintre oldDelegate) => false;
}

/// Un coffre à couvercle bombé, cerclé d'or, serrure en trou de clé, et
/// une lueur qui s'échappe.
class _CoffrePeintre extends CustomPainter {
  const _CoffrePeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final b = _cadre(size, 1.15);
    final u = b.width / 100;
    final corps = Rect.fromLTWH(
      b.left + 14 * u,
      b.top + 44 * u,
      72 * u,
      38 * u,
    );
    final couvercle = Rect.fromLTWH(
      corps.left,
      b.top + 18 * u,
      corps.width,
      28 * u,
    );
    // Lueur.
    final lueur = Offset(corps.center.dx, corps.top);
    canvas.drawCircle(
      lueur,
      40 * u,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AuryelColors.goldLight.withValues(alpha: 0.45),
            AuryelColors.goldLight.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: lueur, radius: 40 * u)),
    );
    const bois = Color(0xFF4A2F5E);
    const boisFonce = Color(0xFF2E1D3D);
    // Corps.
    final rrCorps = RRect.fromRectAndCorners(
      corps,
      bottomLeft: Radius.circular(4 * u),
      bottomRight: Radius.circular(4 * u),
    );
    canvas.drawRRect(
      rrCorps,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bois, boisFonce],
        ).createShader(corps),
    );
    // Couvercle bombé.
    final dome = Path()
      ..moveTo(couvercle.left, couvercle.bottom)
      ..lineTo(couvercle.left, couvercle.top + 12 * u)
      ..quadraticBezierTo(
        couvercle.center.dx,
        couvercle.top - 10 * u,
        couvercle.right,
        couvercle.top + 12 * u,
      )
      ..lineTo(couvercle.right, couvercle.bottom)
      ..close();
    canvas.drawPath(
      dome,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF5E3D75), bois],
        ).createShader(couvercle),
    );
    final or = _or(b);
    // Ferrures.
    canvas.drawPath(dome, _trait(2.2 * u, AuryelColors.gold));
    canvas.drawRRect(rrCorps, _trait(2.2 * u, AuryelColors.gold));
    canvas.drawRect(
      Rect.fromLTWH(corps.left, corps.top - 2 * u, corps.width, 4 * u),
      or,
    );
    for (final x in [corps.left + 14 * u, corps.right - 18 * u]) {
      canvas.drawRect(
        Rect.fromLTWH(
          x,
          couvercle.top + 2 * u,
          4 * u,
          corps.bottom - couvercle.top - 2 * u,
        ),
        or,
      );
    }
    // Serrure.
    final serrure = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(corps.center.dx, corps.top + 10 * u),
        width: 14 * u,
        height: 16 * u,
      ),
      Radius.circular(3 * u),
    );
    canvas.drawRRect(serrure, or);
    canvas.drawCircle(
      Offset(corps.center.dx, corps.top + 8 * u),
      2.4 * u,
      Paint()..color = AuryelColors.backgroundDeep,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(corps.center.dx, corps.top + 12.5 * u),
        width: 1.8 * u,
        height: 5 * u,
      ),
      Paint()..color = AuryelColors.backgroundDeep,
    );
    // Étincelles.
    final p = Paint()..color = AuryelColors.goldLight;
    canvas.drawPath(
      _etoile(Offset(b.left + 10 * u, b.top + 14 * u), 4 * u, 1.4 * u, 4),
      p,
    );
    canvas.drawPath(
      _etoile(Offset(b.right - 8 * u, b.top + 24 * u), 3 * u, 1 * u, 4),
      p,
    );
  }

  @override
  bool shouldRepaint(_CoffrePeintre oldDelegate) => false;
}

/// Un pendule de cristal au bout de son fil, l'arc de son balancement en
/// pointillé et une étoile pour point d'attache.
class _PendulePeintre extends CustomPainter {
  const _PendulePeintre();

  @override
  void paint(Canvas canvas, Size size) {
    final b = _cadre(size, 1.1);
    final u = b.width / 100;
    final attache = Offset(b.center.dx, b.top + 6 * u);
    const angle = 0.28;
    final longueur = 50 * u;
    final bout = attache + Offset(math.sin(angle), math.cos(angle)) * longueur;
    // Arc du balancement.
    final arc = Rect.fromCircle(center: attache, radius: longueur + 12 * u);
    for (var i = 0; i < 9; i++) {
      final a = math.pi / 2 - 0.55 + i * (1.1 / 8);
      canvas.drawCircle(
        attache + Offset(math.cos(a), math.sin(a)) * arc.width / 2,
        1.1 * u,
        Paint()..color = AuryelColors.gold.withValues(alpha: 0.55),
      );
    }
    // Fil.
    canvas.drawLine(attache, bout, _trait(1.1 * u, AuryelColors.goldLight));
    // Cristal.
    final d = math.atan2(bout.dy - attache.dy, bout.dx - attache.dx);
    canvas.save();
    canvas.translate(bout.dx, bout.dy);
    canvas.rotate(d - math.pi / 2);
    final cristal = Path()
      ..moveTo(0, 0)
      ..lineTo(-11 * u, 11 * u)
      ..lineTo(0, 34 * u)
      ..lineTo(11 * u, 11 * u)
      ..close();
    final zone = Rect.fromLTWH(-11 * u, 0, 22 * u, 34 * u);
    canvas.drawPath(cristal, _or(zone));
    canvas.drawLine(
      Offset(0, 0),
      Offset(0, 34 * u),
      _trait(0.7 * u, AuryelColors.goldDark),
    );
    canvas.drawLine(
      Offset(-11 * u, 11 * u),
      Offset(11 * u, 11 * u),
      _trait(0.7 * u, AuryelColors.goldDark),
    );
    canvas.drawCircle(
      Offset(-3.5 * u, 8 * u),
      1.4 * u,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
    canvas.restore();
    // Attache étoilée.
    canvas.drawPath(
      _etoile(attache, 5 * u, 2 * u, 4),
      Paint()..color = AuryelColors.goldLight,
    );
    // Halo sous le cristal.
    final sol = Offset(b.center.dx, b.bottom - 4 * u);
    canvas.drawOval(
      Rect.fromCenter(center: sol, width: 40 * u, height: 7 * u),
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                AuryelColors.gold.withValues(alpha: 0.35),
                AuryelColors.gold.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCenter(center: sol, width: 40 * u, height: 7 * u),
            ),
    );
  }

  @override
  bool shouldRepaint(_PendulePeintre oldDelegate) => false;
}
