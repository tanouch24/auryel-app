import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../api/readings_api.dart';
import '../api/rewards_api.dart';
import '../data/reading.dart';
import '../data/web_stripe_gateway.dart' show webCheckoutErrorMessage;
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/restauration_info.dart' show kMessageAchatAutreCompte;
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import 'relatives_screen.dart';
import '../config/app_mode.dart';

// Lectures approfondies à l'unité (11/10/2026) : catalogue, « Mes lectures »
// et écran de lecture. Prix toujours lus dans le Store ; aucune mise en avant
// en détresse ; une lecture payée n'est jamais perdue (rédaction rejouable).

const _kMonths = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String _frDate(DateTime d) {
  final l = d.toLocal();
  return '${l.day} ${_kMonths[l.month - 1]} ${l.year}';
}

Future<(ReadingsApi, String)?> _readingsApi(BuildContext context) async {
  final auth = AuthScope.maybeOf(context);
  final api = auth?.readingsApi;
  if (auth == null || api == null) return null;
  final token = await auth.currentToken();
  if (token == null || token.isEmpty) return null;
  return (api, token);
}

/// Choix d'un proche de « Mes proches » pour une lecture de couple. Propose
/// d'en ajouter un s'il n'y en a aucun. `null` si rien n'est choisi.
Future<Relative?> pickRelativeForReading(BuildContext context) async {
  final auth = AuthScope.maybeOf(context);
  final api = auth?.rewardsApi;
  final token = await auth?.currentToken();
  if (api == null || token == null || token.isEmpty) return null;
  List<Relative> relatives;
  try {
    relatives = await api.listRelatives(token);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tes proches sont momentanément indisponibles.'),
        ),
      );
    }
    return null;
  }
  if (!context.mounted) return null;
  if (relatives.isEmpty) {
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajoute d’abord un proche'),
        content: const Text(
          'La lecture de couple se fait avec une personne de « Mes proches ». '
          'Ajoute-la, puis reviens ici.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Plus tard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ouvrir Mes proches'),
          ),
        ],
      ),
    );
    if (add == true && context.mounted) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const RelativesScreen()));
    }
    return null;
  }
  return showModalBottomSheet<Relative>(
    context: context,
    backgroundColor: AuryelColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          Text('Avec qui ?', style: AuryelText.displaySerif(fontSize: 26)),
          const SizedBox(height: 10),
          for (final r in relatives)
            ListTile(
              key: ValueKey('reading-relative-${r.id}'),
              contentPadding: EdgeInsets.zero,
              leading: const PhosphorIcon(
                PhosphorIconsLight.heart,
                color: AuryelColors.goldLight,
              ),
              title: Text(
                r.name,
                style: AuryelText.body(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textCream,
                ),
              ),
              subtitle: r.relation.isEmpty
                  ? null
                  : Text(
                      r.relation,
                      style: AuryelText.body(color: AuryelColors.textMuted),
                    ),
              onTap: () => Navigator.pop(ctx, r),
            ),
        ],
      ),
    ),
  );
}

class _ReadingsScaffold extends StatelessWidget {
  const _ReadingsScaffold({required this.children, this.actions});

  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AuryelColors.textCream,
        actions: actions,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

Widget _overline(String text) => Text(
  text,
  style: AuryelText.overline(color: AuryelColors.goldLight)
      .copyWith(fontSize: 10, letterSpacing: 2.6),
);

// ===========================================================================
// Carte d'entrée (Explorer)
// ===========================================================================

/// Entrée « Lectures approfondies » sous la grille de l'Explorer. Masquée en
/// détresse (aucune mise en avant commerciale).
class ReadingsEntryCard extends StatelessWidget {
  const ReadingsEntryCard({super.key});

  @override
  Widget build(BuildContext context) {
    // iPhone (19/11/2026) : pas de lectures « ton année, ton couple »
    // (règle Apple 4.3(b)) ; elles restent sur Android et le site.
    if (modeReflexion) return const SizedBox.shrink();
    if (ConsultationScope.maybeOf(context)?.distress ?? false) {
      return const SizedBox.shrink();
    }
    // Tant qu'aucun prix Store de lecture n'est chargé (produits pas encore
    // créés dans la console), pas d'entrée vers une offre « bientôt ».
    // « Mes lectures » (Profil) reste accessible.
    if (!(PurchaseScope.maybeOf(context)?.hasReadingProducts ?? false)) {
      return const SizedBox.shrink();
    }
    final radius = BorderRadius.circular(22);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('explorer-readings'),
        borderRadius: radius,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ReadingsCatalogScreen(),
          ),
        ),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: AuryelColors.glassSurface,
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Row(
            children: [
              const PhosphorIcon(
                PhosphorIconsLight.scroll,
                size: 30,
                color: AuryelColors.goldLight,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lectures approfondies',
                      style: AuryelText.displaySerif(fontSize: 21),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      coachText(
                        'Ton année, ton couple : écrites par ton guide, à garder.',
                      ),
                      style: AuryelText.body(
                        fontSize: 12.5,
                        height: 1.3,
                        color: AuryelColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const PhosphorIcon(
                PhosphorIconsLight.caretRight,
                size: 18,
                color: AuryelColors.goldLight,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Catalogue
// ===========================================================================

class ReadingsCatalogScreen extends StatefulWidget {
  const ReadingsCatalogScreen({super.key});

  @override
  State<ReadingsCatalogScreen> createState() => _ReadingsCatalogScreenState();
}

class _ReadingsCatalogScreenState extends State<ReadingsCatalogScreen> {
  ReadingCatalog? _catalog;
  bool _error = false;
  bool _started = false;
  PurchaseController? _purchase;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = PurchaseScope.maybeOf(context);
    if (!identical(p, _purchase)) {
      _purchase?.removeListener(_onPurchase);
      _purchase = p;
      _purchase?.addListener(_onPurchase);
    }
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _purchase?.removeListener(_onPurchase);
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final a = await _readingsApi(context);
      if (a == null) throw StateError('no api');
      final c = await a.$1.catalog(a.$2);
      if (mounted) setState(() => _catalog = c);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  /// Achat enregistré par le serveur : on ouvre la lecture (rédaction).
  void _onPurchase() {
    final p = _purchase;
    final reading = p?.deliveredReading;
    if (!mounted || p == null || reading == null) return;
    p.clearDeliveredReading();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReadingScreen(readingId: reading.id, initial: reading),
      ),
    );
  }

  Future<void> _buy(ReadingProduct product) async {
    final p = _purchase;
    if (p == null) return;
    String? relativeId;
    if (product.needsRelative) {
      final r = await pickRelativeForReading(context);
      if (r == null) return;
      relativeId = r.id;
    }
    await p.buyReading(product.productId, relativeId: relativeId);
  }

  void _openMine() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const MyReadingsScreen()));

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final purchase = PurchaseScope.maybeOf(context);
    final distress =
        (catalog?.distress ?? false) ||
        (ConsultationScope.maybeOf(context)?.distress ?? false);
    return _ReadingsScaffold(
      actions: [
        TextButton(
          key: const Key('readings-mine'),
          onPressed: _openMine,
          child: Text(
            'Mes lectures',
            style: AuryelText.body(
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        ),
      ],
      children: [
        _overline('AURYEL · LECTURES APPROFONDIES'),
        const SizedBox(height: 6),
        Text(
          'Une lecture à garder',
          style: AuryelText.displaySerif(fontSize: 34, height: 1.05),
        ),
        const SizedBox(height: 6),
        Text(
          coachText(
            'Ton guide prend le temps d’écrire pour toi, à partir de ton profil '
            'et de ce que vous vous êtes dit. Tu la retrouves dans « Mes '
            'lectures ».',
          ),
          style: AuryelText.body(
            fontSize: 14,
            height: 1.4,
            color: AuryelColors.textMuted,
          ),
        ),
        const SizedBox(height: 20),
        if (distress)
          const _DistressNote()
        else if (_error)
          _RetryNote(
            text: 'Les lectures sont momentanément indisponibles.',
            onRetry: _load,
          )
        else if (catalog == null)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: AuryelColors.goldLight),
            ),
          )
        else ...[
          if (purchase != null) _PurchaseBanner(controller: purchase),
          for (final product in catalog.products)
            _ReadingProductCard(
              product: product,
              storeProduct: purchase?.readingProduct(product.productId),
              enabled: purchase?.canBuyReading(product.productId) ?? false,
              onBuy: () => _buy(product),
            ),
          const SizedBox(height: 6),
          Text(
            'Achat unique, sans abonnement. Lecture à visée de '
            'divertissement et de bien-être : elle ne remplace pas un avis '
            'médical, juridique ou financier.',
            style: AuryelText.body(
              fontSize: 11.5,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _DistressNote extends StatelessWidget {
  const _DistressNote();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('readings-distress'),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AuryelColors.glassBorder),
    ),
    child: Text(
      coachText(
        'Pour l’instant, prends soin de toi : ton guide reste là si tu as '
        'besoin de parler. Si tu traverses un moment très difficile, appelle '
        'le 3114 (gratuit, 24 h/24) ou le 112 en cas d’urgence.',
      ),
      style: AuryelText.body(
        fontSize: 14.5,
        height: 1.5,
        color: AuryelColors.textSecondary,
      ),
    ),
  );
}

class _RetryNote extends StatelessWidget {
  const _RetryNote({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: AuryelText.body(color: AuryelColors.textSecondary)),
      TextButton.icon(
        onPressed: onRetry,
        icon: const PhosphorIcon(
          PhosphorIconsLight.arrowClockwise,
          size: 16,
          color: AuryelColors.goldLight,
        ),
        label: Text(
          'Réessayer',
          style: AuryelText.body(color: AuryelColors.goldLight),
        ),
      ),
    ],
  );
}

class _PurchaseBanner extends StatelessWidget {
  const _PurchaseBanner({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    final (String? text, bool retry) = switch (controller.readingState) {
      ReadingPurchaseState.purchasing ||
      ReadingPurchaseState.verifying => ('Validation de ton achat…', false),
      ReadingPurchaseState.pendingStore => (
        'Paiement en attente de confirmation par le Store. Ta lecture '
            'arrivera dès qu’il sera validé.',
        false,
      ),
      ReadingPurchaseState.verifyRetryable => (
        'Ton achat est bien reçu, mais sa confirmation n’a pas abouti. '
            'Réessaie : tu ne paieras pas une seconde fois.',
        true,
      ),
      ReadingPurchaseState.requiresAuthentication => (
        'Reconnecte-toi pour recevoir ta lecture.',
        true,
      ),
      ReadingPurchaseState.verifyFatal => (
        controller.readingError == 'account_mismatch'
            ? kMessageAchatAutreCompte
            : 'Cet achat n’a pas pu être validé. Si tu as été débité·e, '
                  'écris-nous depuis l’Aide.',
        false,
      ),
      ReadingPurchaseState.storeError => (
        (kIsWeb ? webCheckoutErrorMessage(controller.readingError) : null) ??
            'L’achat n’a pas abouti. Tu peux réessayer.',
        false,
      ),
      _ => (null, false),
    };
    if (text == null) return const SizedBox.shrink();
    return Container(
      key: const Key('readings-purchase-banner'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: AuryelColors.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: AuryelText.body(
                fontSize: 13.5,
                height: 1.4,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          if (retry && controller.hasReadingPendingRetry)
            TextButton(
              onPressed: controller.retryReadingVerification,
              child: Text(
                'Réessayer',
                style: AuryelText.body(
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReadingProductCard extends StatelessWidget {
  const _ReadingProductCard({
    required this.product,
    required this.storeProduct,
    required this.enabled,
    required this.onBuy,
  });

  final ReadingProduct product;
  final ProductDetails? storeProduct;
  final bool enabled;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final price = storeProduct?.price.trim() ?? '';
    final hasPrice = price.isNotEmpty && price != 'NaN' && price != '0';
    return Container(
      key: ValueKey('reading-product-${product.productId}'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PhosphorIcon(
                product.needsRelative
                    ? PhosphorIconsLight.heart
                    : PhosphorIconsLight.sunHorizon,
                size: 22,
                color: AuryelColors.goldLight,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  product.title,
                  style: AuryelText.displaySerif(fontSize: 26),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            product.description,
            style: AuryelText.body(
              fontSize: 14,
              height: 1.45,
              color: AuryelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'CE QUE TU REÇOIS',
            style: AuryelText.overline(color: AuryelColors.textMuted),
          ),
          const SizedBox(height: 6),
          for (final line in product.includes)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: PhosphorIcon(
                      PhosphorIconsLight.check,
                      size: 15,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      line,
                      style: AuryelText.body(
                        fontSize: 13.5,
                        height: 1.35,
                        color: AuryelColors.textCream,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          AuryelGoldButton(
            key: ValueKey('reading-buy-${product.productId}'),
            label: hasPrice
                ? 'Recevoir ma lecture · $price'
                : 'Bientôt disponible',
            enabled: hasPrice && enabled,
            onTap: onBuy,
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// Mes lectures
// ===========================================================================

class MyReadingsScreen extends StatefulWidget {
  const MyReadingsScreen({super.key});

  @override
  State<MyReadingsScreen> createState() => _MyReadingsScreenState();
}

class _MyReadingsScreenState extends State<MyReadingsScreen> {
  List<Reading>? _items;
  bool _error = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final a = await _readingsApi(context);
      if (a == null) throw StateError('no api');
      final list = await a.$1.list(a.$2);
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _open(Reading r) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReadingScreen(readingId: r.id)),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final distress = ConsultationScope.maybeOf(context)?.distress ?? false;
    return _ReadingsScaffold(
      children: [
        _overline('AURYEL · MES LECTURES'),
        const SizedBox(height: 6),
        Text(
          'Mes lectures',
          style: AuryelText.displaySerif(fontSize: 34, height: 1.05),
        ),
        const SizedBox(height: 20),
        if (_error)
          _RetryNote(
            text: 'Tes lectures sont momentanément indisponibles.',
            onRetry: _load,
          )
        else if (items == null)
          const Center(
            child: CircularProgressIndicator(color: AuryelColors.goldLight),
          )
        else if (items.isEmpty) ...[
          Text(
            'Aucune lecture pour l’instant.',
            style: AuryelText.body(
              fontSize: 14.5,
              color: AuryelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Par exemple : « Ton année à venir » ou « Lecture de couple ». '
            'Ton guide l’écrit pour toi à partir de ton profil, puis elle '
            'reste ici, à relire quand tu veux.',
            style: AuryelText.body(
              fontSize: 13.5,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 16),
          // Exemple de lecture (02/12/2026) : l'écran vide montre ce qu'on y
          // trouvera, au lieu d'une seule phrase.
          Container(
            key: const Key('readings-example'),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: BoxDecoration(
              color: AuryelColors.glassSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AuryelColors.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EXEMPLE',
                  style: AuryelText.body(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.gold,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ton année à venir',
                  style: AuryelText.displaySerif(fontSize: 20, height: 1.15),
                ),
                const SizedBox(height: 8),
                Text(
                  '« Le printemps t’ouvre une porte que tu attendais depuis '
                  'longtemps. En amour, une rencontre simple change ta façon '
                  'de voir les choses. Au travail, l’automne récompense ta '
                  'patience… »',
                  style: AuryelText.body(
                    fontSize: 13,
                    height: 1.45,
                    color: AuryelColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Douze mois, thème par thème, écrits pour toi.',
                  style: AuryelText.body(
                    fontSize: 12,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (!distress) ...[
            const SizedBox(height: 16),
            AuryelGoldButton(
              key: const Key('readings-discover'),
              label: 'Découvrir les lectures',
              onTap: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => const ReadingsCatalogScreen(),
                ),
              ),
            ),
          ],
        ] else
          for (final r in items)
            _ReadingTile(reading: r, onTap: () => _open(r)),
      ],
    );
  }
}

class _ReadingTile extends StatelessWidget {
  const _ReadingTile({required this.reading, required this.onTap});

  final Reading reading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = switch (reading.status) {
      ReadingStatus.ready => null,
      ReadingStatus.needsRelative => 'À compléter : choisis le proche',
      ReadingStatus.generating => 'En cours d’écriture…',
      ReadingStatus.failed => 'À reprendre : touche pour réessayer',
      ReadingStatus.pending => 'Prête à être écrite',
    };
    final date = reading.createdAt == null ? '' : _frDate(reading.createdAt!);
    final radius = BorderRadius.circular(20);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('reading-tile-${reading.id}'),
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: AuryelColors.glassSurface,
              borderRadius: radius,
              border: Border.all(color: AuryelColors.glassBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reading.title,
                  style: AuryelText.displaySerif(fontSize: 21, height: 1.1),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (reading.advisorName != null) reading.advisorName!,
                    if (date.isNotEmpty) date,
                  ].join(' · '),
                  style: AuryelText.body(
                    fontSize: 12,
                    color: AuryelColors.textMuted,
                  ),
                ),
                if (status != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    status,
                    style: AuryelText.body(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ] else if ((reading.excerpt ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    reading.excerpt!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 13,
                      height: 1.35,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// Lecture
// ===========================================================================

enum _Phase { loading, writing, ready, needsRelative, notNow, failed, error }

class ReadingScreen extends StatefulWidget {
  const ReadingScreen({
    super.key,
    required this.readingId,
    this.initial,
    this.pollInterval = const Duration(seconds: 6),
  });

  final String readingId;
  final Reading? initial;
  final Duration pollInterval;

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  Reading? _reading;
  _Phase _phase = _Phase.loading;
  bool _started = false;
  bool _disposed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _reading = widget.initial;
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _setPhase(_Phase p, [Reading? r]) {
    if (_disposed || !mounted) return;
    setState(() {
      _phase = p;
      if (r != null) _reading = r;
    });
  }

  Future<void> _start() async {
    final initial = widget.initial;
    if (initial != null && initial.isReady) {
      _setPhase(_Phase.ready, initial);
      return;
    }
    final a = await _readingsApi(context);
    if (a == null) {
      _setPhase(_Phase.error);
      return;
    }
    try {
      final r = await a.$1.get(a.$2, widget.readingId);
      if (r.isReady) {
        _setPhase(_Phase.ready, r);
        return;
      }
      _reading = r;
      if (r.status == ReadingStatus.needsRelative) {
        _setPhase(_Phase.needsRelative, r);
        return;
      }
      if (r.status == ReadingStatus.generating) {
        _setPhase(_Phase.writing, r);
        await _poll();
        return;
      }
    } catch (_) {
      // On tente quand même la rédaction (la lecture existe côté serveur).
    }
    await _generate();
  }

  Future<void> _generate({String? relativeId}) async {
    _setPhase(_Phase.writing);
    if (!mounted) return;
    final a = await _readingsApi(context);
    if (a == null) {
      _setPhase(_Phase.error);
      return;
    }
    try {
      final r = await a.$1.generate(
        a.$2,
        widget.readingId,
        relativeId: relativeId,
      );
      if (r.isReady) {
        _setPhase(_Phase.ready, r);
      } else {
        _reading = r;
        await _poll();
      }
    } on ApiException catch (e) {
      switch (e.code) {
        case 'relative_required':
          _setPhase(_Phase.needsRelative);
        case 'not_now':
          _setPhase(_Phase.notNow);
        case 'generation_failed':
          _setPhase(_Phase.failed);
        default:
          _setPhase(e.statusCode == 404 ? _Phase.error : _Phase.failed);
      }
    } on ApiNetworkException {
      // Délai dépassé : le serveur continue souvent d'écrire. On relit.
      await _poll();
    } catch (_) {
      _setPhase(_Phase.failed);
    }
  }

  Future<void> _poll() async {
    _setPhase(_Phase.writing);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(widget.pollInterval);
      if (_disposed || !mounted) return;
      final a = await _readingsApi(context);
      if (a == null) break;
      try {
        final r = await a.$1.get(a.$2, widget.readingId);
        if (r.isReady) {
          _setPhase(_Phase.ready, r);
          return;
        }
        if (r.status == ReadingStatus.failed ||
            r.status == ReadingStatus.pending) {
          _setPhase(_Phase.failed, r);
          return;
        }
      } catch (_) {}
    }
    _setPhase(_Phase.failed);
  }

  Future<void> _chooseRelative() async {
    final r = await pickRelativeForReading(context);
    if (r == null || !mounted) return;
    await _generate(relativeId: r.id);
  }

  void _share() {
    final r = _reading;
    final content = r?.content;
    if (r == null || content == null) return;
    final sections = parseReadingSections(content);
    final first = sections.expand((s) => s.paragraphs).take(2).join('\n\n');
    SharePlus.instance.share(
      ShareParams(
        text: '${r.title}\n\n$first\n\n— lu sur Auryel #auryel',
        subject: r.title,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _reading;
    return _ReadingsScaffold(
      actions: [
        if (_phase == _Phase.ready)
          IconButton(
            key: const Key('reading-share'),
            tooltip: 'Partager un extrait',
            onPressed: _share,
            icon: const PhosphorIcon(
              PhosphorIconsLight.shareNetwork,
              color: AuryelColors.goldLight,
            ),
          ),
      ],
      children: switch (_phase) {
        _Phase.ready when r != null => _readingBody(r),
        _Phase.loading || _Phase.writing => [
          const SizedBox(height: 60),
          const Center(
            child: CircularProgressIndicator(color: AuryelColors.goldLight),
          ),
          const SizedBox(height: 22),
          Text(
            r?.advisorName != null
                ? '${r!.advisorName} écrit ta lecture…'
                : coachText('Ton guide écrit ta lecture…'),
            key: const Key('reading-writing'),
            textAlign: TextAlign.center,
            style: AuryelText.quote(fontSize: 20),
          ),
          const SizedBox(height: 8),
          Text(
            'Cela peut prendre une minute. Tu peux quitter cet écran : elle '
            't’attendra dans « Mes lectures ».',
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 13,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
        _Phase.needsRelative => [
          Text('Avec qui ?', style: AuryelText.displaySerif(fontSize: 30)),
          const SizedBox(height: 8),
          Text(
            coachText(
              'Ta lecture de couple est réglée. Choisis la personne de « Mes '
              'proches » que ton guide va lire avec toi.',
            ),
            style: AuryelText.body(fontSize: 14.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          AuryelGoldButton(
            key: const Key('reading-choose-relative'),
            label: 'Choisir le proche',
            onTap: _chooseRelative,
          ),
        ],
        _Phase.notNow => [
          Text(
            'Ta lecture t’attend',
            style: AuryelText.displaySerif(fontSize: 30),
          ),
          const SizedBox(height: 8),
          Text(
            'Elle est bien réglée et sera écrite un peu plus tard. Pour '
            'l’instant, prends soin de toi. Si tu traverses un moment très '
            'difficile, appelle le 3114 (gratuit, 24 h/24) ou le 112.',
            key: const Key('reading-not-now'),
            style: AuryelText.body(fontSize: 14.5, height: 1.5),
          ),
        ],
        _ => [
          Text(
            'Ta lecture n’a pas pu être écrite',
            style: AuryelText.displaySerif(fontSize: 28, height: 1.1),
          ),
          const SizedBox(height: 8),
          Text(
            'Elle reste réglée : réessaie, tu ne paieras pas une seconde fois.',
            style: AuryelText.body(fontSize: 14.5, height: 1.45),
          ),
          const SizedBox(height: 18),
          AuryelGoldButton(
            key: const Key('reading-retry'),
            label: 'Réessayer',
            onTap: () => _generate(),
          ),
        ],
      },
    );
  }

  List<Widget> _readingBody(Reading r) {
    final sections = parseReadingSections(r.content ?? '');
    final by = [
      if (r.advisorName != null) 'Écrite par ${r.advisorName}',
      if (r.createdAt != null) _frDate(r.createdAt!),
    ].join(' · ');
    return [
      _overline('LECTURE APPROFONDIE'),
      const SizedBox(height: 8),
      Text(
        r.title,
        key: const Key('reading-title'),
        style: AuryelText.displaySerif(fontSize: 32, height: 1.08),
      ),
      if (by.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          by,
          style: AuryelText.body(fontSize: 12.5, color: AuryelColors.textMuted),
        ),
      ],
      const SizedBox(height: 18),
      const StarOrnament(),
      const SizedBox(height: 10),
      for (final s in sections) ...[
        if (s.title.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            s.title,
            style: AuryelText.displaySerif(
              fontSize: 24,
              color: AuryelColors.goldLight,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
        ],
        for (final p in s.paragraphs)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              p,
              style: AuryelText.body(
                fontSize: 15.5,
                height: 1.6,
                color: AuryelColors.textCream,
              ),
            ),
          ),
      ],
      const SizedBox(height: 14),
      const StarOrnament(),
      const SizedBox(height: 12),
      Text(
        'Lecture à visée de divertissement et de bien-être.',
        textAlign: TextAlign.center,
        style: AuryelText.body(fontSize: 11.5, color: AuryelColors.textMuted),
      ),
    ];
  }
}
