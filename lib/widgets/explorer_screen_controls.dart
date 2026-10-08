import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';

/// Retour commun aux expériences Explorer : placé dans la SafeArea et
/// dépourvu de dépendance au bouton système Android.
class ExplorerBackButton extends StatelessWidget {
  const ExplorerBackButton({super.key, this.tooltip = 'Retour'});

  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('explorer-back-button'),
    tooltip: tooltip,
    onPressed: () => Navigator.of(context).maybePop(),
    icon: const PhosphorIcon(
      PhosphorIconsRegular.arrowLeft,
      size: 21,
      color: AuryelColors.textMuted,
    ),
  );
}

/// Champ d’écriture reconnaissable immédiatement, avec un traitement discret
/// accordé au fond sombre et aux accents chauds d’Auryel.
InputDecoration explorerInputDecoration({
  required String label,
  required String hint,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(13),
    borderSide: const BorderSide(color: AuryelColors.warmBorder),
  );

  return InputDecoration(
    labelText: label,
    hintText: hint,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: AuryelColors.surface.withValues(alpha: 0.76),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    labelStyle: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
    hintStyle: AuryelText.body(fontSize: 14, color: AuryelColors.textMuted),
    counterStyle: AuryelText.body(fontSize: 11, color: AuryelColors.textMuted),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: const BorderSide(color: AuryelColors.goldDark, width: 1.2),
    ),
  );
}
