import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Message du guide (affichage seul, jamais envoyé au serveur) qui propose
/// d'ajouter Auryel à l'écran d'accueil : sa voix, sa bulle, un pas-à-pas
/// très court, « Ouvrir dans Safari », « Plus tard », « Comment faire ? ».
class InstallNudgeBubble extends StatelessWidget {
  const InstallNudgeBubble({
    super.key,
    required this.text,
    required this.steps,
    required this.onLater,
    required this.onHowTo,
    this.onOpenSafari,
  });

  final String text;
  final List<String> steps;
  final VoidCallback? onOpenSafari;
  final VoidCallback onLater;
  final VoidCallback onHowTo;

  @override
  Widget build(BuildContext context) {
    final body = AuryelText.body(
      fontSize: 14.5,
      height: 1.45,
      color: AuryelColors.textCream,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('chat-install-nudge'),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: AuryelColors.backgroundMid.withValues(alpha: 0.92),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: AuryelColors.hairlineGold),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text, style: body),
            const SizedBox(height: 8),
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}.',
                      style: AuryelText.body(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(steps[i], style: body)),
                  ],
                ),
              ),
            if (onOpenSafari != null) ...[
              const SizedBox(height: 12),
              AuryelGoldButton(
                key: const Key('chat-install-nudge-safari'),
                label: 'Ouvrir dans Safari',
                onTap: onOpenSafari!,
              ),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton(
                  key: const Key('chat-install-nudge-howto'),
                  onPressed: onHowTo,
                  child: Text(
                    'Comment faire ?',
                    style: AuryelText.body(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  key: const Key('chat-install-nudge-later'),
                  onPressed: onLater,
                  child: Text(
                    'Plus tard',
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
