import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';

/// Retour discret quand une action de l'utilisateur échoue (réseau, serveur).
///
/// Une SnackBar sobre, aux couleurs Auryel, qui remplace la précédente :
/// jamais d'erreur avalée en silence. Le message se termine par « Réessaie. ».
/// Sans `ScaffoldMessenger` (tests isolés), ne fait rien.
void showRetrySnackBar(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const Key('action-error-snackbar'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AuryelColors.surfaceLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AuryelColors.hairlineGold),
        ),
        content: Text(
          message,
          style: AuryelText.body(fontSize: 14, color: AuryelColors.textCream),
        ),
      ),
    );
}
