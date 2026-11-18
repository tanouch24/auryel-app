import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../data/structured_explorer.dart';
import '../theme/auryel_theme.dart';
import 'advisors_carousel.dart' show kAdvisors;
import 'icones_gravees.dart';

/// Hashtag de marque, ajouté à chaque partage (18/11/2026, Nathanyel).
const String kHashtagAuryel = '#auryel';

/// Ajoute #auryel à un texte de partage s'il n'y est pas déjà.
String avecHashtagAuryel(String texte) =>
    texte.contains(kHashtagAuryel) ? texte : '${texte.trim()} $kHashtagAuryel';

/// Lien Play Store avec suivi de la source (Google Play Install Referrer).
/// Le jour du parrainage, le code personnel s'ajoute ici sans rien casser.
String explorerShareStoreLink(String experienceType) {
  final referrer = Uri.encodeComponent(
    'utm_source=share&utm_medium=explorer&utm_campaign=$experienceType',
  );
  return 'https://play.google.com/store/apps/details?id=com.auryel.auryel'
      '&referrer=$referrer';
}

/// Contenu partageable d'un résultat Explorer : UNIQUEMENT une phrase clé du
/// résultat, jamais la lecture complète ni rien de la consultation.
class ExplorerShareContent {
  const ExplorerShareContent({
    required this.experienceType,
    required this.label,
    required this.phrase,
    required this.invitation,
  });

  final String experienceType;
  final String label;
  final String phrase;
  final String invitation;

  static const _maxPhrase = 170;

  /// `null` si le résultat n'a pas de phrase exploitable.
  static ExplorerShareContent? fromReading(StructuredExplorerReading reading) {
    final type = reading.experienceType;
    String v(String key) => (reading.result[key] ?? '').toString().trim();
    final (label, raw, invitation) = switch (type) {
      'palm' => (
        'LECTURE DE LA MAIN',
        PalmReadingPresentation.fromResult(reading.result).hook,
        'Et toi, que dit ta main ?',
      ),
      'coffee' => (
        'MARC DE CAFÉ',
        v('reflection'),
        'Et toi, que dit ta tasse ?',
      ),
      'dreams' => (
        'LECTURE DE RÊVE',
        v('reflection').isNotEmpty ? v('reflection') : v('title'),
        'Et toi, que disent tes rêves ?',
      ),
      'compatibility' => (
        'COMPATIBILITÉ',
        v('summary').isNotEmpty ? v('summary') : v('title'),
        'Et toi, quelle est ta dynamique amoureuse ?',
      ),
      _ => ('AURYEL', '', 'Découvre ton guide personnel'),
    };
    final phrase = shorten(raw);
    if (phrase.isEmpty) return null;
    return ExplorerShareContent(
      experienceType: type,
      label: label,
      phrase: phrase,
      invitation: invitation,
    );
  }

  /// Coupe à la fin d'une phrase si possible, sinon sur un mot, sous
  /// [_maxPhrase] caractères. Aussi utilisé par la carte du jour (étape 7).
  static String shorten(String text) {
    final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length <= _maxPhrase) return t;
    final window = t.substring(0, _maxPhrase);
    final end = window.lastIndexOf(RegExp(r'[.!?…](\s|$)'));
    if (end >= 60) return window.substring(0, end + 1);
    final space = window.lastIndexOf(' ');
    return '${window.substring(0, space > 0 ? space : _maxPhrase)}…';
  }
}

/// Image verticale 9:16 (export 1080×1920) : visuel de l'expérience, phrase
/// clé, guide, invitation. Même direction que l'accueil premium.
class ExplorerSharePoster extends StatelessWidget {
  const ExplorerSharePoster({
    super.key,
    required this.content,
    required this.guideName,
    this.boundaryKey,
  });

  final ExplorerShareContent content;
  final String guideName;
  final GlobalKey? boundaryKey;

  static const double aspectRatio = 1080 / 1920;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: boundaryKey,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, c) {
            // Tout est dessiné pour 360 de large puis mis à l'échelle.
            return FittedBox(
              child: SizedBox(width: 360, height: 640, child: _poster()),
            );
          },
        ),
      ),
    );
  }

  Widget _poster() => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: AuryelColors.backgroundDeep),
      Image.asset(
        'assets/images/explorer/share_${content.experienceType}.jpg',
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.3, 0.62, 1],
            colors: [
              Color(0xCC120E17),
              Color(0x55120E17),
              Color(0xE6120E17),
              Color(0xFF120E17),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(30, 34, 30, 30),
        child: Column(
          children: [
            Text(
              'AURYEL',
              style: AuryelText.displaySerif(
                fontSize: 17,
                weight: 600,
                letterSpacing: 6.5,
                color: AuryelColors.goldLight,
              ),
            ),
            const Spacer(),
            Text(
              content.label,
              textAlign: TextAlign.center,
              style: AuryelText.overline(color: AuryelColors.goldLight)
                  .copyWith(fontSize: 9.5, letterSpacing: 2.8),
            ),
            const SizedBox(height: 12),
            Text(
              // Espaces insécables : « » ne se retrouvent jamais seuls.
              '«\u00A0${content.phrase}\u00A0»',
              textAlign: TextAlign.center,
              style: AuryelText.quote(
                fontSize: 23,
                color: AuryelColors.textCream,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              // Sans guide (Oui / Non, chiffre mystère…) : juste la marque.
              guideName.isEmpty ? 'Auryel' : '$guideName, ton guide Auryel',
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 11.5,
                color: AuryelColors.textSecondary,
              ),
            ),
            const SizedBox(height: 34),
            Row(
              children: [
                Expanded(
                  child: Container(height: 1, color: AuryelColors.hairlineGold),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: IconeGravee(
                    IconeAuryel.etoile,
                    taille: 11,
                    couleur: AuryelColors.goldLight,
                  ),
                ),
                Expanded(
                  child: Container(height: 1, color: AuryelColors.hairlineGold),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              content.invitation,
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(fontSize: 20),
            ),
            const SizedBox(height: 6),
            Text(
              'Auryel · sur Google Play',
              style: AuryelText.body(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  /// Export PNG 1080 px de large.
  static Future<Uint8List?> capturePng(GlobalKey key) async {
    try {
      final obj = key.currentContext?.findRenderObject();
      if (obj is! RenderRepaintBoundary || obj.size.width <= 0) return null;
      final ratio = (1080 / obj.size.width).clamp(1.0, 6.0);
      final ui.Image image = await obj
          .toImage(pixelRatio: ratio)
          .timeout(const Duration(seconds: 3));
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (_) {
      return null;
    }
  }
}

typedef ExplorerShareCallback = Future<void> Function({
  required Uint8List image,
  required String text,
});

Future<void> _defaultShare({required Uint8List image, required String text}) =>
    SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [
          XFile.fromData(image, mimeType: 'image/png', name: 'auryel.png'),
        ],
      ),
    );

/// « Partager mon résultat » : aperçu de l'image puis menu de partage.
/// Masqué si le résultat n'a pas de phrase partageable.
class ExplorerShareButton extends StatelessWidget {
  const ExplorerShareButton({super.key, required this.reading, this.onShare});

  final StructuredExplorerReading reading;
  final ExplorerShareCallback? onShare;

  /// Le guide qui a fait CETTE lecture (`advisor_id` serveur), pas un état
  /// local : l'image signe toujours avec le bon prénom.
  static String guideNameFor(String advisorId) {
    for (final a in kAdvisors) {
      if (a.guideKey == advisorId) return a.name;
    }
    return 'Ton guide';
  }

  @override
  Widget build(BuildContext context) {
    final content = ExplorerShareContent.fromReading(reading);
    if (content == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: Key('explorer-share-${reading.experienceType}'),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AuryelColors.backgroundDeep,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _ShareSheet(
          content: content,
          guideName: guideNameFor(reading.advisorId),
          onShare: onShare ?? _defaultShare,
        ),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: AuryelColors.hairlineGold),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      ),
      icon: const PhosphorIcon(
        PhosphorIconsLight.shareFat,
        size: 18,
        color: AuryelColors.goldLight,
      ),
      label: Text(
        'Partager mon résultat',
        style: AuryelText.body(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AuryelColors.goldLight,
        ),
      ),
    );
  }
}

/// 18/11/2026 : partage d'un résultat qui n'est pas une lecture Explorer du
/// serveur (Oui / Non, chiffre mystère, compatibilité par signes…). Même
/// aperçu, même image, même #auryel.
Future<void> ouvrirPartageResultat(
  BuildContext context, {
  required ExplorerShareContent content,
  String guideName = '',
  ExplorerShareCallback? onShare,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AuryelColors.backgroundDeep,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => _ShareSheet(
    content: content,
    guideName: guideName,
    onShare: onShare ?? _defaultShare,
  ),
);

/// Bouton « Partager » des résultats (même style que celui des lectures).
class BoutonPartagerResultat extends StatelessWidget {
  const BoutonPartagerResultat({
    super.key,
    required this.content,
    this.guideName = '',
    this.onShare,
  });

  final ExplorerShareContent content;
  final String guideName;
  final ExplorerShareCallback? onShare;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: Key('partager-${content.experienceType}'),
    onPressed: () => ouvrirPartageResultat(
      context,
      content: content,
      guideName: guideName,
      onShare: onShare,
    ),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
      side: const BorderSide(color: AuryelColors.hairlineGold),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
    ),
    icon: const PhosphorIcon(
      PhosphorIconsLight.shareFat,
      size: 18,
      color: AuryelColors.goldLight,
    ),
    label: Text(
      'Partager',
      style: AuryelText.body(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AuryelColors.goldLight,
      ),
    ),
  );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({
    required this.content,
    required this.guideName,
    required this.onShare,
  });

  final ExplorerShareContent content;
  final String guideName;
  final ExplorerShareCallback onShare;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final png = await ExplorerSharePoster.capturePng(_key);
    if (!mounted) return;
    if (png == null) {
      setState(() => _busy = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('L’image n’a pas pu être préparée.')),
      );
      return;
    }
    try {
      await widget.onShare(
        image: png,
        text:
            '${widget.content.invitation} $kHashtagAuryel '
            '${explorerShareStoreLink(widget.content.experienceType)}',
      );
    } catch (_) {
      // Partage annulé ou indisponible : rien à signaler.
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AuryelColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: (height * 0.52).clamp(280.0, 520.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ExplorerSharePoster(
                  content: widget.content,
                  guideName: widget.guideName,
                  boundaryKey: _key,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const PhosphorIcon(
                  PhosphorIconsLight.lockSimple,
                  size: 14,
                  color: AuryelColors.textMuted,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Seule cette phrase est partagée. Ta lecture reste privée.',
                    style: AuryelText.body(
                      fontSize: 12,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 54,
              width: double.infinity,
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(27),
                child: InkWell(
                  key: const Key('explorer-share-confirm'),
                  borderRadius: BorderRadius.circular(27),
                  onTap: _busy ? null : _share,
                  child: Ink(
                    decoration: BoxDecoration(
                      gradient: AuryelColors.goldMetalGradient,
                      borderRadius: BorderRadius.circular(27),
                    ),
                    child: Center(
                      child: Text(
                        _busy ? 'Préparation…' : 'Partager',
                        style: AuryelText.button().copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
