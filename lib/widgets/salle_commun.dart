import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';

/// Joue un jeu de la Salle du Tarot : `jeu` parmi roue, gratter, coffre,
/// pendule ; `choix` seulement pour le coffre (0..2) et le pendule.
typedef SalleJouer = Future<SallePartie> Function(String jeu, Object? choix);

/// « 1 jeton », « 4 jetons ».
String salleJetonsLibelle(int n) => '$n jeton${n > 1 ? 's' : ''}';

/// Ce que la Salle transmet à l'écran d'un jeu qu'elle ouvre : l'état du
/// jeu ce jour-là, le solde et de quoi jouer. Un écran de jeu le lit avec
/// [SalleContexte.maybeOf].
class SalleContexte extends InheritedWidget {
  const SalleContexte({
    super.key,
    required this.jeu,
    required this.jetons,
    required this.onJouer,
    required super.child,
  });

  final SalleJeu jeu;
  final int jetons;
  final SalleJouer onJouer;

  static SalleContexte? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SalleContexte>();

  @override
  bool updateShouldNotify(SalleContexte old) =>
      old.jeu != jeu || old.jetons != jetons || old.onJouer != onJouer;
}

/// Le décor commun des écrans de la Salle : fond nuit violette semé
/// d'étoiles, barre du haut (retour + titre), zone de jeu qui défile, pied
/// optionnel (bouton d'action) toujours visible.
class SalleJeuCadre extends StatelessWidget {
  const SalleJeuCadre({
    super.key,
    required this.titre,
    required this.child,
    this.pied,
  });

  final String titre;
  final Widget child;
  final Widget? pied;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: SalleFond(
        child: SafeArea(
          child: Column(
            children: [
              SalleBarre(titre: titre),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  child: child,
                ),
              ),
              if (pied != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: pied,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La barre du haut : retour à gauche, titre serif doré centré.
class SalleBarre extends StatelessWidget {
  const SalleBarre({super.key, required this.titre, this.action});

  final String titre;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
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
              titre,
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
          // Équilibre le bouton retour pour garder le titre centré.
          action ?? const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// Fond de la Salle : dégradé de nuit, halo violet en haut, poussière
/// d'étoiles dorées fixe (aucune animation).
class SalleFond extends StatelessWidget {
  const SalleFond({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _CielPeintre())),
          ),
          child,
        ],
      ),
    );
  }
}

class _CielPeintre extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Halo violet, haut de l'écran.
    final centre = Offset(size.width / 2, size.height * 0.12);
    final rayon = size.width * 0.95;
    canvas.drawCircle(
      centre,
      rayon,
      Paint()
        ..shader = RadialGradient(
          colors: [
            AuryelColors.haloViolet.withValues(alpha: 0.5),
            AuryelColors.haloViolet.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: centre, radius: rayon)),
    );
    // Étoiles : graine fixe, même ciel à chaque dessin.
    final alea = math.Random(7);
    final p = Paint();
    for (var i = 0; i < 46; i++) {
      final x = alea.nextDouble() * size.width;
      final y = alea.nextDouble() * size.height;
      final r = 0.5 + alea.nextDouble() * 1.1;
      p.color = AuryelColors.goldLight.withValues(
        alpha: 0.12 + alea.nextDouble() * 0.3,
      );
      canvas.drawCircle(Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(_CielPeintre oldDelegate) => false;
}

/// Le résultat d'un jeu : titre éventuel, message dans un cartouche doré,
/// gain (seulement s'il y en a un) et bonus de série.
class SalleResultat extends StatelessWidget {
  const SalleResultat({
    super.key,
    required this.message,
    required this.gain,
    required this.bonusSerie,
    this.titre,
  });

  final String message;
  final int gain;
  final int bonusSerie;
  final String? titre;

  @override
  Widget build(BuildContext context) {
    final reduit = MediaQuery.disableAnimationsOf(context);
    final duree = reduit ? Duration.zero : const Duration(milliseconds: 560);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduit ? 1 : 0, end: 1),
      duration: duree,
      curve: Curves.easeOutCubic,
      builder: (_, o, child) => Opacity(
        opacity: o,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - o)),
          child: child,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (titre != null) ...[
            Text(
              titre!,
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 26,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(
            key: const Key('salle-resultat-message'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AuryelColors.haloViolet.withValues(alpha: 0.28),
                  AuryelColors.surface.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AuryelText.quote(fontSize: 20),
            ),
          ),
          if (gain > 0) ...[
            const SizedBox(height: 14),
            Text(
              '+${salleJetonsLibelle(gain)}',
              key: const Key('salle-resultat-gain'),
              style: AuryelText.displaySerif(
                fontSize: 34,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
          if (bonusSerie > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Série de 7 jours : +${salleJetonsLibelle(bonusSerie)}',
              key: const Key('salle-resultat-serie'),
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 20,
                weight: 600,
                color: AuryelColors.gold,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
