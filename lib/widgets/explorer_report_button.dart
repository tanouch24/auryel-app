import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';
import 'ai_report_sheet.dart';

/// « Signaler ce résultat » sous un résultat Explorer (exigence Google Play
/// et Apple : tout contenu généré par l'IA doit pouvoir être signalé).
///
/// Réutilise la feuille du chat ; le serveur vérifie que la lecture
/// (`readingId`) appartient au compte. Confirmation affichée UNIQUEMENT sur
/// un 2xx réel — jamais de faux succès. Sans identifiant de lecture, le bouton
/// n'est pas affiché.
class ExplorerReportButton extends StatelessWidget {
  const ExplorerReportButton({
    super.key,
    required this.experienceType,
    required this.readingId,
  });

  final String experienceType;
  final String? readingId;

  Future<void> _report(BuildContext context) async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.aiReportApi;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final id = readingId;
    final submitted = await showAiReportSheet(
      context,
      onSubmit: (reason, comment) async {
        if (api == null || auth == null || id == null) return false;
        final token = await auth.currentToken();
        if (token == null || token.isEmpty) return false;
        try {
          await api.report(
            bearer: token,
            reason: reason,
            readingId: id,
            experienceType: experienceType,
            comment: comment,
          );
          return true;
        } catch (_) {
          return false;
        }
      },
    );
    if (!submitted) return;
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Merci. Ton signalement a bien été transmis.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final id = readingId;
    if (id == null || id.isEmpty) return const SizedBox.shrink();
    return Center(
      child: TextButton.icon(
        key: Key('explorer-report-$experienceType'),
        onPressed: () => _report(context),
        style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
        icon: const PhosphorIcon(
          PhosphorIconsLight.flag,
          size: 15,
          color: AuryelColors.textMuted,
        ),
        label: Text(
          'Signaler ce résultat',
          style: AuryelText.body(fontSize: 12.5, color: AuryelColors.textMuted),
        ),
      ),
    );
  }
}
