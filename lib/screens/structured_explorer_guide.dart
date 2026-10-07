import 'dart:async';

import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../data/consultation.dart';
import '../data/explorer_context.dart';
import '../data/structured_explorer.dart';
import '../screens/chat_screen.dart';
import '../state/auryel_state.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../widgets/advisors_carousel.dart';

Future<void> openStructuredExplorerGuide(
  BuildContext context,
  StructuredExplorerReading reading,
) async {
  final state = AuryelStateScope.of(context);
  final auth = AuthScope.maybeOf(context);
  final persistedAdvisor =
      (reading.experienceType == 'palm' || reading.experienceType == 'coffee')
      ? advisorByGuideKey(reading.advisorId)
      : null;
  final advisor =
      persistedAdvisor ?? advisorByName(state.selectedAdvisor ?? '');
  final userId = auth?.account?.userId ?? state.userId ?? '';
  final title = switch (reading.experienceType) {
    'dreams' => 'Lecture de rêve',
    'compatibility' => 'Compatibilité',
    'palm' => 'Lecture de la main',
    'coffee' => 'Marc de café',
    _ => 'Explorer',
  };
  final persistedSummary = (reading.result['guide_summary'] ?? '')
      .toString()
      .trim();
  final fallbackSummary = switch (reading.experienceType) {
    'dreams' => 'Une lecture de rêve est disponible pour cette conversation.',
    'compatibility' =>
      'Une lecture de compatibilité est disponible pour cette conversation.',
    _ => 'Une lecture Explorer est disponible pour cette conversation.',
  };
  final contextValue = ExplorerContext.fromStructuredReading(
    sourceType: reading.experienceType,
    readingId: reading.readingId,
    userId: userId,
    advisorId: advisor.guideKey,
    createdAt: reading.createdAt,
    title: title,
    summary: persistedSummary.isNotEmpty ? persistedSummary : fallbackSummary,
  );
  await ExplorerContextStore().save(contextValue);
  unawaited(
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      'explorer_talk_to_guide_clicked',
      properties: {
        'source_type': reading.experienceType,
        'advisor_id': advisor.guideKey,
      },
      idempotencyKey: 'explorer_talk:${reading.readingId}',
    ),
  );
  final controller = ConsultationScope.maybeReadOf(context);
  await controller?.refreshConsultations();
  if (!context.mounted) return;
  ConsultationSummaryDto? existing;
  for (final item
      in controller?.consultations ?? const <ConsultationSummaryDto>[]) {
    if (item.advisorId == advisor.guideKey) {
      existing = item;
      break;
    }
  }
  final navigator = Navigator.of(context);
  if (existing != null) {
    _logAttached(context, reading, advisor.guideKey);
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          consultationId: existing!.id,
          advisor: advisor,
          explorerContext: contextValue,
        ),
      ),
    );
    return;
  }
  if (controller == null) return;
  try {
    final token = await auth?.currentToken();
    if (token == null || token.isEmpty) return;
    final dto = await controller.openAdvisor(advisor.guideKey);
    if (!context.mounted) return;
    _logAttached(context, reading, advisor.guideKey);
    await navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          consultationId: dto.id,
          advisor: advisor,
          explorerContext: contextValue,
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connexion impossible — réessaie.')),
      );
    }
  }
}

void _logAttached(
  BuildContext context,
  StructuredExplorerReading reading,
  String advisorId,
) {
  unawaited(
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      'explorer_context_attached',
      properties: {
        'source_type': reading.experienceType,
        'advisor_id': advisorId,
      },
      idempotencyKey: 'explorer_attached:${reading.readingId}',
    ),
  );
}
