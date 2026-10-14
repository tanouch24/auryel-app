import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';

/// Trois choix « Femme / Homme / Ne pas préciser » (valeurs « f », « m »,
/// « »). `value == null` : rien de choisi.
class GenderChoice extends StatelessWidget {
  const GenderChoice({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String>? onChanged;

  static const options = [
    ('f', 'Femme'),
    ('m', 'Homme'),
    ('', 'Ne pas préciser'),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, label) in options)
          ChoiceChip(
            key: Key('gender-$label'),
            label: Text(label),
            selected: value == v,
            onSelected: onChanged == null ? null : (_) => onChanged!(v),
            showCheckmark: false,
            labelStyle: AuryelText.body(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: value == v
                  ? AuryelColors.backgroundDeep
                  : AuryelColors.textCream,
            ),
            selectedColor: AuryelColors.gold,
            backgroundColor: AuryelColors.glassSurface,
            side: BorderSide(
              color: value == v ? AuryelColors.gold : AuryelColors.hairlineGold,
            ),
            shape: const StadiumBorder(),
          ),
      ],
    );
  }
}
