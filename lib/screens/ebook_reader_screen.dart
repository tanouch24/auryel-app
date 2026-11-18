import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../theme/auryel_theme.dart';
import '../widgets/premium_page_scaffold.dart';
import '../config/app_mode.dart';

/// Lecteur interne des guides Bien-être.
class EbookReaderScreen extends StatelessWidget {
  const EbookReaderScreen({super.key, required this.title, required this.url});

  final String title;
  final String url;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return PremiumPageScaffold(title: title, body: const _LoadError());
    }
    return PremiumPageScaffold(
      title: title,
      body: PdfViewer.uri(
        uri,
        params: PdfViewerParams(
          backgroundColor: AuryelColors.backgroundDeep,
          margin: 12,
          loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
              EbookLoadingIndicator(
                bytesDownloaded: bytesDownloaded,
                totalBytes: totalBytes,
              ),
          errorBannerBuilder: (context, error, stackTrace, documentRef) =>
              const _LoadError(),
        ),
      ),
    );
  }
}

/// Chargement du PDF : progression réelle quand la taille est connue.
class EbookLoadingIndicator extends StatelessWidget {
  const EbookLoadingIndicator({
    super.key,
    required this.bytesDownloaded,
    required this.totalBytes,
  });

  final int bytesDownloaded;
  final int? totalBytes;

  double? get progress {
    final total = totalBytes;
    if (total == null || total <= 0) return null;
    return (bytesDownloaded / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final value = progress;
    return Center(
      key: const Key('ebook-loading'),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: CircularProgressIndicator(
                value: value,
                strokeWidth: 2.4,
                color: AuryelColors.goldLight,
                backgroundColor: AuryelColors.glassBorder,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              coachText('Ton guide s’ouvre…'),
              style: AuryelText.displaySerif(fontSize: 22),
            ),
            const SizedBox(height: 6),
            Text(
              value == null ? 'Un instant.' : '${(value * 100).round()} %',
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const PhosphorIcon(
            PhosphorIconsLight.bookOpen,
            size: 40,
            color: AuryelColors.goldLight,
          ),
          const SizedBox(height: 16),
          Text(
            coachText(
              'Ce guide est momentanément indisponible. Réessaie plus tard.',
            ),
            textAlign: TextAlign.center,
            style: AuryelText.body(color: AuryelColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}
