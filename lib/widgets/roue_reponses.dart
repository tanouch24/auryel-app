import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Roue en réponses (21/11/2026, décision de Nathanyel), Android et iPhone.
///
/// Elle offre des RÉPONSES, jamais des minutes : +1, +2 ou +3. Aucune case
/// perdante. Le tirage est fait par le serveur (+1 : 70 %, +2 : 25 %,
/// +3 : 5 %) et la roue s'arrête sur la case tirée. Deux droits possibles,
/// décidés par le serveur : une fois par compte et par téléphone quand les
/// 3 réponses offertes sont épuisées, ou une roue envoyée depuis Auryel
/// Control (notification `gift_wheel`, valable 48 h par défaut).
class RoueReponsesDialog extends StatefulWidget {
  const RoueReponsesDialog({
    super.key,
    required this.guideName,
    required this.onSpin,
    this.spinDuration = const Duration(milliseconds: 4200),
    this.random,
    this.retryDelays = const [Duration(seconds: 1), Duration(seconds: 3)],
  });

  final String guideName;

  /// Tour côté serveur : renvoie le gain, ou lève en cas d'échec.
  final Future<RoueTour> Function() onSpin;
  final Duration spinDuration;

  /// Choix de la case parmi celles du gain tiré (tests).
  final math.Random? random;

  /// Pauses avant de rejouer le tour après une coupure réseau (J7). Le
  /// serveur ne tire qu'une fois par droit : rejouer relit le gain.
  final List<Duration> retryDelays;

  /// Cases de la roue : uniquement des gains possibles, +1 plus fréquent à
  /// l'œil comme dans le tirage réel.
  static const List<int> cases = [1, 2, 1, 3, 1, 2];

  static String libelle(int n) => '+$n réponse${n > 1 ? 's' : ''}';

  /// Affiche la roue ; renvoie le tour gagné (ou `null`).
  static Future<RoueTour?> show(
    BuildContext context, {
    required String guideName,
    required Future<RoueTour> Function() onSpin,
  }) async {
    if (_showing) return null;
    _showing = true;
    try {
      return await showDialog<RoueTour?>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            RoueReponsesDialog(guideName: guideName, onSpin: onSpin),
      );
    } finally {
      _showing = false;
    }
  }

  static bool _showing = false;

  @override
  State<RoueReponsesDialog> createState() => _RoueReponsesDialogState();
}

class _RoueReponsesDialogState extends State<RoueReponsesDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.spinDuration,
  );
  late final Animation<double> _turn = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  bool _spinning = false;
  bool _done = false;
  RoueTour? _tour;
  String? _erreur;
  double _finalRotation = 0;

  static double get _segAngle => 2 * math.pi / RoueReponsesDialog.cases.length;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _spin() async {
    if (_spinning || _done) return;
    setState(() {
      _spinning = true;
      _erreur = null;
    });
    // Le gain vient du serveur AVANT l'animation : la roue s'arrête
    // exactement sur une case de ce gain.
    RoueTour? tour;
    try {
      tour = await _spinAvecReprise();
    } on ApiException catch (e) {
      // 409 : la roue a déjà été tournée (souvent : réseau coupé pendant le
      // tour). Le serveur renvoie alors le gain crédité : on l'affiche.
      tour = RoueTour.depuisDejaTourne(e);
      if (tour == null) {
        if (!mounted) return;
        setState(() {
          _spinning = false;
          _erreur = e.statusCode == 410
              ? 'Cette roue n’est plus disponible.'
              : e.statusCode == 409
              ? 'Cette roue a déjà été tournée : ton gain est sur ton compte.'
              : 'La roue ne répond pas. Réessaie dans un instant.';
          _done = e.statusCode == 410 || e.statusCode == 409;
        });
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _spinning = false;
        _erreur =
            'Pas de connexion. Vérifie ton réseau et réessaie : '
            'si la roue a déjà tourné, ton gain s’affichera.';
      });
      return;
    }
    if (!mounted) return;
    final indices = [
      for (var i = 0; i < RoueReponsesDialog.cases.length; i++)
        if (RoueReponsesDialog.cases[i] == tour.prize) i,
    ];
    final index = indices.isEmpty
        ? 0
        : indices[(widget.random ?? math.Random()).nextInt(indices.length)];
    _finalRotation = 6 * 2 * math.pi - (index + 0.5) * _segAngle;
    await _controller.forward().orCancel.catchError((Object _) {});
    if (!mounted) return;
    setState(() {
      _spinning = false;
      _done = true;
      _tour = tour;
    });
  }

  /// Tour serveur, rejoué après une coupure réseau (pas après une réponse
  /// d'erreur du serveur). Rejouer est sans risque : un droit ne se tire
  /// qu'une fois, la 2e réponse est 409 avec le gain déjà crédité.
  Future<RoueTour> _spinAvecReprise() async {
    for (var essai = 0; ; essai++) {
      try {
        return await widget.onSpin();
      } on ApiException {
        rethrow;
      } catch (_) {
        if (essai >= widget.retryDelays.length || !mounted) rethrow;
        await Future<void>.delayed(widget.retryDelays[essai]);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final gain = _tour?.prize ?? 0;
    final gagne = _done && gain > 0;
    return Dialog(
      backgroundColor: AuryelColors.backgroundMid,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: AuryelColors.hairlineGold),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              gagne
                  ? RoueReponsesDialog.libelle(gain)
                  : '${widget.guideName} a un cadeau pour toi',
              key: const Key('roue-titre'),
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 26,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              gagne
                  ? '${widget.guideName} t’offre $gain réponse${gain > 1 ? 's' : ''}.'
                  : _erreur ??
                        'Lance la roue : 1, 2 ou 3 réponses offertes, à tous '
                            'les coups.',
              key: const Key('roue-texte'),
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 260,
              height: 280,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned(
                    top: 18,
                    child: AnimatedBuilder(
                      animation: _turn,
                      builder: (_, _) => Transform.rotate(
                        angle: _turn.value * _finalRotation,
                        child: const SizedBox(
                          width: 256,
                          height: 256,
                          child: CustomPaint(painter: _RouePainter()),
                        ),
                      ),
                    ),
                  ),
                  const CustomPaint(
                    size: Size(28, 30),
                    painter: _PointerPainter(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (!_done)
              AuryelGoldButton(
                key: const Key('roue-lancer'),
                label: _spinning ? 'La roue tourne…' : 'Lancer la roue',
                enabled: !_spinning,
                onTap: _spin,
              )
            else
              AuryelGoldButton(
                key: const Key('roue-continuer'),
                label: gagne ? 'Continuer avec ${widget.guideName}' : 'Fermer',
                onTap: () => Navigator.of(
                  context,
                  rootNavigator: true,
                ).pop(gagne ? _tour : null),
              ),
            TextButton(
              key: const Key('roue-reglement'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Règlement'),
                  content: const Text(
                    'Roue offerte, gratuite et sans achat. Chaque case fait '
                    'gagner des réponses de ton guide : +1 (7 fois sur 10), '
                    '+2 (un peu moins d’une fois sur 4) ou +3 (1 fois sur 20). '
                    'Une seule roue par compte et par téléphone quand tes '
                    'réponses offertes sont épuisées, et une par envoi '
                    'reçu, valable jusqu’à la date indiquée. Sans valeur '
                    'monétaire.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('OK'),
                    ),
                  ],
                ),
              ),
              child: Text(
                'Règlement',
                style: AuryelText.body(
                  fontSize: 12,
                  color: AuryelColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Roue gravée : cases sombres et violettes, filets et couronne d'or, petites
/// étoiles gravées entre les libellés.
class _RouePainter extends CustomPainter {
  const _RouePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cases = RoueReponsesDialog.cases;
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final seg = 2 * math.pi / cases.length;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < cases.length; i++) {
      final start = -math.pi / 2 + i * seg;
      canvas.drawArc(
        rect,
        start,
        seg,
        true,
        Paint()
          ..color = i.isEven
              ? AuryelColors.surfaceLight
              : AuryelColors.haloViolet,
      );
      final n = cases[i];
      final label = TextPainter(
        text: TextSpan(
          children: [
            TextSpan(
              text: '+$n',
              style: AuryelText.displaySerif(
                fontSize: 30,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
            TextSpan(
              text: '\nréponse${n > 1 ? 's' : ''}',
              style: AuryelText.body(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(start + seg / 2 + math.pi / 2);
      label.paint(canvas, Offset(-label.width / 2, -radius * 0.82));
      canvas.restore();
    }

    final filet = Paint()
      ..color = AuryelColors.gold
      ..strokeWidth = 1.5;
    final etoile = Paint()..color = AuryelColors.gold;
    for (var i = 0; i < cases.length; i++) {
      final a = -math.pi / 2 + i * seg;
      canvas.drawLine(
        center,
        center + Offset(math.cos(a), math.sin(a)) * radius,
        filet,
      );
      // Petite étoile gravée sur la couronne, à chaque séparation.
      final p = center + Offset(math.cos(a), math.sin(a)) * (radius - 9);
      canvas.drawCircle(p, 2.4, etoile);
    }
    canvas.drawCircle(
      center,
      radius - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = AuryelColors.gold,
    );
    canvas.drawCircle(
      center,
      radius - 16,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = AuryelColors.hairlineGold,
    );
    canvas.drawCircle(center, 24, Paint()..color = AuryelColors.backgroundDeep);
    canvas.drawCircle(
      center,
      24,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AuryelColors.gold,
    );
    // Étoile à quatre branches au centre.
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final r = k.isEven ? 13.0 : 4.0;
      final a = -math.pi / 2 + k * math.pi / 4;
      final pt = center + Offset(math.cos(a), math.sin(a)) * r;
      k == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = AuryelColors.goldLight);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = AuryelColors.goldLight);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AuryelColors.goldDark,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Parcours complet : demande au serveur, roue, crédit, mise à jour.
class RoueReponsesFlow {
  /// Propose la roue si le serveur l'autorise. [grantId] : roue d'une
  /// notification. [seulementEnvoyee] : à l'ouverture de l'appli, seule une
  /// roue envoyée (push) est proposée. Renvoie le gain, ou `null`.
  static Future<RoueTour?> proposer(
    BuildContext context, {
    required String guideName,
    String? grantId,
    bool seulementEnvoyee = false,
  }) async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return null;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty || !context.mounted) return null;
      final installation = await auth.installationId();
      final droit = await api.checkRoue(
        token,
        installationId: installation,
        grantId: grantId,
      );
      if (!context.mounted) return null;
      if (!droit.eligible || droit.grantId == null) {
        // Notification ouverte trop tard : un mot doux, pas de roue.
        if (grantId != null && droit.expire) {
          messenger?.showSnackBar(
            const SnackBar(
              key: Key('roue-expiree'),
              content: Text(
                'Cette roue n’est plus disponible. Une autre viendra bientôt.',
              ),
            ),
          );
        }
        return null;
      }
      if (seulementEnvoyee && droit.source != 'push') return null;
      FocusManager.instance.primaryFocus?.unfocus();
      final consultation = ConsultationScope.maybeReadOf(context);
      final rewards = RewardsScope.maybeReadOf(context);
      final tour = await RoueReponsesDialog.show(
        context,
        guideName: guideName,
        onSpin: () => api.tournerRoue(token, droit.grantId!),
      );
      // Toujours relire le solde : après une coupure, le gain a pu être
      // crédité même si la roue n'a pas pu l'afficher.
      consultation?.refreshAll();
      await rewards?.refresh();
      return tour;
    } catch (_) {
      return null;
    }
  }
}
