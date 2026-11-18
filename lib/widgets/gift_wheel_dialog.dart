import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';
import '../config/app_mode.dart';

/// Roue cadeau (09/10/2026) : proposée une seule fois quand le temps gratuit
/// s'épuise. Toutes les cases sont des minutes offertes et la roue s'arrête
/// toujours sur « +3 min » : aucune case perdante, aucun hasard annoncé.
/// Le crédit réel est décidé et appliqué par le serveur ([onSpin]).
class GiftWheelDialog extends StatefulWidget {
  const GiftWheelDialog({
    super.key,
    required this.guideName,
    required this.onSpin,
    this.spinDuration = const Duration(milliseconds: 4200),
    this.variant = GiftWheelVariant.minutes,
  });

  /// Roue minutes (fin du temps gratuit) ou roue « question offerte ».
  final GiftWheelVariant variant;

  final String guideName;

  /// Appel serveur ; `null` si l'appel a échoué.
  final Future<GiftWheelResult?> Function() onSpin;
  final Duration spinDuration;

  static const List<int> segments = [1, 2, 3, 5, 1, 10, 2, 3];

  /// Roue « question offerte » : s'arrête toujours sur une case Question.
  static const List<String> questionLabels = [
    '+1 min',
    '+2 min',
    'Question',
    '+3 min',
    'Question',
    '+1 min',
    '+2 min',
    'Question',
  ];

  /// Case sur laquelle la roue s'arrête (« +3 min »).
  static const int winningIndex = 2;

  /// Affiche la roue ; renvoie le résultat serveur (ou `null`).
  static Future<GiftWheelResult?> show(
    BuildContext context, {
    required String guideName,
    required Future<GiftWheelResult?> Function() onSpin,
    GiftWheelVariant variant = GiftWheelVariant.minutes,
  }) async {
    // Jamais deux roues empilées (deux déclencheurs proches) : la 2e ne
    // s'ouvre pas, et un seul tirage part au serveur.
    if (_showing) return null;
    _showing = true;
    try {
      return await showDialog<GiftWheelResult?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => GiftWheelDialog(
          guideName: guideName,
          onSpin: onSpin,
          variant: variant,
        ),
      );
    } finally {
      _showing = false;
    }
  }

  static bool _showing = false;

  @override
  State<GiftWheelDialog> createState() => _GiftWheelDialogState();
}

class _GiftWheelDialogState extends State<GiftWheelDialog>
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
  GiftWheelResult? _result;

  static double get _segAngle => 2 * math.pi / GiftWheelDialog.segments.length;

  /// Rotation finale : 6 tours puis la case gagnante centrée sous le repère.
  static double get _finalRotation =>
      6 * 2 * math.pi - (GiftWheelDialog.winningIndex + 0.5) * _segAngle;

  bool get _question => widget.variant == GiftWheelVariant.question;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _closed = false;

  /// Ferme la roue (une seule fois) en rendant le résultat serveur.
  void _close() {
    if (_closed) return;
    _closed = true;
    Navigator.of(context, rootNavigator: true).pop(_result);
  }

  Future<void> _spin() async {
    if (_spinning || _done) return;
    setState(() => _spinning = true);
    GiftWheelResult? result;
    final call = widget
        .onSpin()
        .then<void>((r) => result = r)
        .catchError((Object _) {});
    await _controller.forward().orCancel.catchError((Object _) {});
    await call;
    if (!mounted) return;
    setState(() {
      _spinning = false;
      _done = true;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final won = _done && (_result?.credited ?? false);
    final minutes = ((_result?.creditedSeconds ?? 180) / 60).round();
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
              _done
                  ? (won ? 'Cadeau !' : 'Oups')
                  : _question
                  ? '${widget.guideName} t’a réservé un tirage'
                  : 'Attends, ${widget.guideName} a un cadeau pour toi',
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 26,
                weight: 600,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _done
                  ? (won
                        ? (_question
                              ? 'Une question offerte à ${widget.guideName}.'
                              : '+$minutes minute${minutes > 1 ? 's' : ''} offerte${minutes > 1 ? 's' : ''} avec ${widget.guideName}.')
                        : 'Ce cadeau n’est plus disponible.')
                  : _question
                  ? coachText(
                      'Lance la roue et gagne une question à ton guide.',
                    )
                  : 'Lance la roue et gagne des minutes en plus.',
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
                        child: SizedBox(
                          width: 256,
                          height: 256,
                          child: CustomPaint(
                            painter: _WheelPainter(
                              _question
                                  ? GiftWheelDialog.questionLabels
                                  : [
                                      for (final m in GiftWheelDialog.segments)
                                        '+$m min',
                                    ],
                            ),
                          ),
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
                key: const Key('gift-wheel-spin'),
                label: _spinning ? 'La roue tourne…' : 'Lancer la roue',
                enabled: !_spinning,
                onTap: _spin,
              )
            else
              AuryelGoldButton(
                key: const Key('gift-wheel-continue'),
                label: won
                    ? (_question
                          ? 'Poser ma question à ${widget.guideName}'
                          : 'Continuer avec ${widget.guideName}')
                    : 'Fermer',
                onTap: _close,
              ),
            TextButton(
              key: const Key('gift-wheel-rules'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Règlement'),
                  content: Text(
                    _question
                        ? coachText(
                            'Roue « question offerte » : proposée après une '
                            'notification, une fois par notification. Le gain '
                            'est garanti : une question complète à ton guide. '
                            'Gratuit, sans achat, sans valeur monétaire.',
                          )
                        : 'Roue cadeau : proposée une seule fois par compte quand '
                              'ton temps gratuit s’épuise. Le gain est garanti : '
                              '3 minutes de consultation. Gratuit, sans achat, '
                              'sans valeur monétaire.',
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

class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.labels);

  final List<String> labels;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final seg = 2 * math.pi / GiftWheelDialog.segments.length;
    final rect = Rect.fromCircle(center: center, radius: radius);

    for (var i = 0; i < GiftWheelDialog.segments.length; i++) {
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
      // Libellé, lu depuis le centre vers le bord.
      final label = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: AuryelText.body(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AuryelColors.goldLight,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(start + seg / 2 + math.pi / 2);
      label.paint(canvas, Offset(-label.width / 2, -radius * 0.78));
      canvas.restore();
    }

    final line = Paint()
      ..color = AuryelColors.gold
      ..strokeWidth = 1.5;
    for (var i = 0; i < GiftWheelDialog.segments.length; i++) {
      final a = -math.pi / 2 + i * seg;
      canvas.drawLine(
        center,
        center + Offset(math.cos(a), math.sin(a)) * radius,
        line,
      );
    }
    canvas.drawCircle(
      center,
      radius - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = AuryelColors.gold,
    );
    canvas.drawCircle(center, 22, Paint()..color = AuryelColors.backgroundDeep);
    canvas.drawCircle(
      center,
      22,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AuryelColors.gold,
    );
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

enum GiftWheelVariant { minutes, question }
