import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import 'notification_coordinator.dart';
import 'notification_service.dart';

/// Demande d'autorisation des notifications AU BON MOMENT (plan produit du
/// 08/10/2026) : juste après un vrai échange avec le guide — à partir de la
/// 2e réponse reçue — et jamais à l'ouverture de l'app. Proposée UNE seule
/// fois, et seulement si le système n'a encore jamais demandé l'accord.
class MorningPermissionPrompt {
  MorningPermissionPrompt._();

  static const kAskedKey = 'notif.morning_prompt_asked';
  static const kRepliesKey = 'notif.guide_replies_seen';
  static const minReplies = 2;

  /// À appeler après chaque réponse du guide affichée.
  static Future<void> afterGuideReply(
    BuildContext context, {
    required String guideName,
    AuryelNotificationService? serviceOverride,
  }) async {
    final service =
        serviceOverride ?? NotificationScope.maybeOf(context)?.service;
    if (service == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(kAskedKey) ?? false) return;
      final replies = (prefs.getInt(kRepliesKey) ?? 0) + 1;
      await prefs.setInt(kRepliesKey, replies);
      if (replies < minReplies) return;
      final status = await service.permissionStatus();
      await prefs.setBool(kAskedKey, true);
      if (status != NotificationPermissionStatus.notDetermined) return;
      // Laisse le temps de lire la réponse avant de proposer.
      await Future<void>.delayed(const Duration(milliseconds: 1800));
      if (!context.mounted) return;
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AuryelColors.backgroundDeep,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _PromptSheet(guideName: guideName),
      );
      if (accepted == true) await service.requestPermission();
    } catch (_) {
      // Jamais bloquant pour la conversation.
    }
  }
}

class _PromptSheet extends StatelessWidget {
  const _PromptSheet({required this.guideName});

  final String guideName;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      key: const Key('morning-permission-sheet'),
      padding: const EdgeInsets.fromLTRB(26, 22, 26, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: const PhosphorIcon(
              PhosphorIconsLight.bellRinging,
              size: 28,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Tu veux que $guideName t’écrive chaque matin ?',
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(fontSize: 28, height: 1.12),
          ),
          const SizedBox(height: 10),
          Text(
            'Un petit mot le matin, au plus un par jour.',
            textAlign: TextAlign.center,
            style: AuryelText.quote(fontSize: 18),
          ),
          const SizedBox(height: 22),
          AuryelGoldButton(
            label: 'Oui, avec plaisir',
            onTap: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('morning-permission-later'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Plus tard'),
          ),
        ],
      ),
    ),
  );
}
