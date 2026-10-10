import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Réponse en suspens (09/10/2026) : bulle du guide dont seule la 1re phrase
/// est lisible ; la suite est représentée par des barres floues (la réponse
/// complète n'est générée et envoyée qu'après Premium).
class LockedReplyBubble extends StatelessWidget {
  const LockedReplyBubble({
    super.key,
    required this.guideName,
    required this.firstSentence,
    required this.onUnlock,
  });

  final String guideName;
  final String firstSentence;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final body = AuryelText.body(
      fontSize: 14,
      height: 1.4,
      color: AuryelColors.textCream,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: AuryelColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AuryelColors.hairlineGold),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(firstSentence, style: body),
            const SizedBox(height: 6),
            // Suite masquée : de simples barres floues, jamais un faux texte
            // (la réponse complète n'est générée qu'après Premium).
            ExcludeSemantics(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final f in const [1.0, 0.92, 0.97, 0.6])
                      FractionallySizedBox(
                        widthFactor: f,
                        child: Container(
                          height: 10,
                          margin: const EdgeInsets.only(top: 8),
                          decoration: BoxDecoration(
                            color: AuryelColors.textSecondary.withValues(
                              alpha: 0.35,
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const PhosphorIcon(
                  PhosphorIconsFill.lockSimple,
                  size: 14,
                  color: AuryelColors.goldLight,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$guideName a une réponse pour toi',
                    style: AuryelText.body(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AuryelGoldButton(
              key: const Key('locked-reply-unlock'),
              label: 'Lire la réponse de $guideName',
              onTap: onUnlock,
            ),
          ],
        ),
      ),
    );
  }
}
