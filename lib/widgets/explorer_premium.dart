import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';

/// Section d'un résultat Explorer (style premium partagé par les six
/// expériences) : filet or fin, intitulé en capitales or espacées, texte
/// lisible. Le contenu est rendu tel que le serveur le fournit.
class ExplorerResultSection extends StatelessWidget {
  const ExplorerResultSection({
    super.key,
    required this.title,
    required this.text,
    this.emptyPlaceholder,
  });

  final String title;
  final String text;

  /// Texte affiché si [text] est vide (`null` = section masquée).
  final String? emptyPlaceholder;

  @override
  Widget build(BuildContext context) {
    final body = text.trim().isEmpty ? emptyPlaceholder : text.trim();
    if (body == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 1, color: AuryelColors.hairlineGold),
          const SizedBox(height: 14),
          Text(
            title.toUpperCase(),
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10, letterSpacing: 2.2),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: AuryelText.bodyText(color: AuryelColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
