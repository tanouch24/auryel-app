import 'package:flutter/material.dart';

import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import 'gift_wheel_dialog.dart';
import '../config/app_mode.dart';

/// Roue « question offerte » (09/10/2026), ouverte depuis la notification
/// gift_question ou à l'ouverture de l'app tant que le cadeau est disponible.
/// Le serveur décide de tout. Renvoie `true` si une question a été gagnée.
class QuestionWheelFlow {
  static Future<bool> maybeShow(
    BuildContext context, {
    String? guideName,
  }) async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null || !auth.isSignedIn) return false;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty || !context.mounted) return false;
      final check = await api.checkQuestionWheel(token);
      if (!check.eligible || !context.mounted) return false;
      final rewards = RewardsScope.maybeReadOf(context);
      final result = await GiftWheelDialog.show(
        context,
        guideName: (guideName == null || guideName.isEmpty)
            ? coachText('Ton guide')
            : guideName,
        variant: GiftWheelVariant.question,
        onSpin: () async {
          try {
            return await api.spinQuestionWheel(token);
          } catch (_) {
            return null;
          }
        },
      );
      await rewards?.refresh();
      return result?.credited ?? false;
    } catch (_) {
      return false;
    }
  }
}
