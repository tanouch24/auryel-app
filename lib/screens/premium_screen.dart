import '../analytics/journey.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../config/ads_config.dart';
import '../config/legal_texts.dart';
import '../data/subscription_manager.dart';
import '../data/purchase.dart';
import '../data/web_stripe_gateway.dart' show webCheckoutErrorMessage;
import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../state/meta_consent_controller.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/main_nav_scope.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart';
import 'legal_document_screen.dart';
import 'readings_screen.dart' show ReadingsEntryCard;

/// Écran d'abonnement Premium (F5-C).
///
/// Se branche sur [PurchaseController] (via [PurchaseScope]) pour le tunnel
/// d'achat, et sur [ConsultationController] (via [ConsultationScope]) pour la
/// SOURCE DE VÉRITÉ du droit Premium (`quota.isPremium`) et du temps disponible
/// (`availableTimeLabel`). Aucun appel direct à `InAppPurchase`, aucun droit
/// Premium local, aucun prix inventé (`ProductDetails.price` d'abord ;
/// « 6,99 €/mois » n'est qu'un repli marketing clairement secondaire).
///
/// L'app ne résilie jamais elle-même : « Gérer mon abonnement » ouvre la page
/// officielle Google Play via [SubscriptionManager].
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({
    super.key,
    this.subscriptionManager,
    this.embedded = false,
  });

  /// Onglet « Tarifs » de la barre du bas (14/10/2026) : pas de flèche
  /// retour, et le « paywall vu » n'est compté qu'à l'ouverture de l'onglet.
  final bool embedded;

  /// Test uniquement : sinon [defaultSubscriptionManager].
  final SubscriptionManager? subscriptionManager;

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

/// Vue dédiée au consommable de temps supplémentaire. Elle réutilise
/// exactement le même [PurchaseController] que l’écran Premium, sans afficher
/// ni recréer le tunnel d’abonnement.
/// Feuille « Ajouter du temps » (01/11/2026), ouverte par-dessus l'écran
/// courant (pastille du temps de l'accueil, de Consulter, du chat) : heure
/// supplémentaire et packs en un toucher, avec les mêmes blocs (états
/// d'achat, web, erreurs) que [ExtraHourPurchaseScreen], plus un lien vers
/// Premium. Jamais en détresse : ne s'ouvre pas.
Future<void> showRechargeSheet(BuildContext context) async {
  final consultation = ConsultationScope.maybeReadOf(context);
  if (consultation?.distress ?? false) return;
  final controller = PurchaseScope.maybeOf(context);
  if (controller == null) {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
    return;
  }
  final isPremium = consultation?.quota?.isPremium ?? false;
  final navigator = Navigator.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AuryelColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetContext) => PurchaseScope(
      controller: controller,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
        ),
        child: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => ListView(
            key: const Key('recharge-sheet'),
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AuryelColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Ajouter du temps',
                style: AuryelText.displaySerif(fontSize: 26),
              ),
              const SizedBox(height: 2),
              Text(
                consultation == null
                    ? 'Continue ta consultation sans attendre.'
                    : 'Il te reste ${ConsultationController.formatTotalTime(consultation.time?.totalRemainingSeconds ?? 0)}. '
                          'Ajoute du temps en un toucher.',
                style: AuryelText.body(
                  fontSize: 13,
                  color: AuryelColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              _ExtraHourBlock(controller: controller),
              _PacksBlock(controller: controller),
              if (!isPremium) ...[
                const SizedBox(height: 16),
                OutlinedButton(
                  key: const Key('recharge-sheet-premium'),
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    navigator.push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PremiumScreen(),
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AuryelColors.goldLight,
                    side: const BorderSide(color: AuryelColors.gold),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: const Text('Voir Premium : 4 h chaque mois'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class ExtraHourPurchaseScreen extends StatelessWidget {
  const ExtraHourPurchaseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = PurchaseScope.of(context);
    return PremiumPageScaffold(
      title: 'Ajouter du temps',
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => ListView(
            children: [
              _ExtraHourBlock(controller: controller),
              _PacksBlock(controller: controller),
            ],
          ),
        ),
      ),
    );
  }
}

class _PremiumScreenState extends State<PremiumScreen>
    with WidgetsBindingObserver {
  bool _paywallLogged = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _visible =>
      !widget.embedded ||
      MainNavScope.maybeOf(context)?.currentIndex == kTabTarifs;

  /// Retour dans l'appli avec Tarifs à l'écran : l'offre est rechargée si
  /// elle manquait (10/11/2026).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted || !_visible) return;
    _purchase?.reloadProductsIfNeeded();
  }

  /// Lu SANS dépendance : le rechargement ne doit pas se relancer à chaque
  /// changement d'état de l'achat (boucle si Google Play ne répond pas).
  PurchaseController? get _purchase =>
      context.getInheritedWidgetOfExactType<PurchaseScope>()?.notifier;

  bool _etaitVisible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = _visible;
    final vientDOuvrir = visible && !_etaitVisible;
    _etaitVisible = visible;
    if (!visible) return;
    // Chaque OUVERTURE de Tarifs : l'offre est rechargée si elle manquait.
    if (vientDOuvrir) {
      final purchase = _purchase;
      if (purchase != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) purchase.reloadProductsIfNeeded();
        });
      }
    }
    if (_paywallLogged) return;
    _paywallLogged = true;
    // Meta : « paywall vu » (une fois par ouverture d'écran). No-op sans
    // consentement. Aucune donnée personnelle.
    AnalyticsScope.eventsOf(context).logPaywallViewed();
    Journey.log('paywall_viewed', {'source': 'ecran_premium'});
  }

  @override
  Widget build(BuildContext context) {
    final subscriptionManager = widget.subscriptionManager;
    final controller = PurchaseScope.of(context);
    // Lu SANS dépendance de rebuild ([maybeReadOf]) : c'est le
    // `Listenable.merge` ci-dessous qui nous abonne explicitement à ses
    // `notifyListeners()` — donc l'écran se reconstruit aussi bien sur un
    // événement d'achat (`controller`) qu'sur un simple resync de fond
    // (`ConsultationController.refresh()` / `refreshAll()`), sans lien avec
    // un achat en cours. Corrige le bug audité : avant, seul `controller`
    // était écouté, et un refresh silencieux de la consultation ne
    // reconstruisait jamais cet écran.
    final consultation = ConsultationScope.maybeReadOf(context);
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([controller, consultation]),
              builder: (context, _) => _Body(
                controller: controller,
                embedded: widget.embedded,
                isPremium: consultation?.quota?.isPremium ?? false,
                distress: consultation?.distress ?? false,
                timeLabel: consultation?.availableTimeLabel,
                subscriptionManager:
                    subscriptionManager ?? defaultSubscriptionManager,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.controller,
    this.embedded = false,
    required this.isPremium,
    this.distress = false,
    required this.timeLabel,
    required this.subscriptionManager,
  });

  final PurchaseController controller;
  final bool embedded;
  final bool isPremium;

  /// Dernier quota connu en détresse : offre sans badge, sans prix barré ni
  /// comparaison marketing.
  final bool distress;
  final String? timeLabel;
  final SubscriptionManager subscriptionManager;

  String get _priceLabel {
    return premiumPriceLabel(controller.premiumProduct);
  }

  Future<void> _manage(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await subscriptionManager.openManagement();
    if (!ok) {
      messenger.showSnackBar(
        SnackBar(content: Text(manageSubscriptionFallbackMessage)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Le guide attribué personnalise l'offre ; écran utilisable sans lui.
    final scope = context
        .dependOnInheritedWidgetOfExactType<AuryelStateScope>();
    final rawGuide = scope?.notifier?.selectedAdvisor?.trim();
    final guideName = (rawGuide == null || rawGuide.isEmpty) ? null : rawGuide;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!embedded)
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Retour',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const PhosphorIcon(
                  PhosphorIconsRegular.arrowLeft,
                  size: 21,
                  color: AuryelColors.textSecondary,
                ),
              ),
            ),
          SizedBox(height: embedded ? 16 : 10),
          PremiumPageHeading(
            eyebrow: 'Auryel · Premium',
            title: isPremium || guideName == null
                ? 'Choisis ton expérience Auryel'
                : 'Continue avec $guideName',
          ),
          const SizedBox(height: 16),
          const StarOrnament(),
          const SizedBox(height: 20),
          if (isPremium)
            _ActiveBlock(
              timeLabel: timeLabel,
              onManage: () => _manage(context),
              // Web : rien à restaurer (achats Stripe connus du serveur).
              onRestore: !kIsWeb && controller.canRestore
                  ? controller.restorePurchases
                  : null,
            )
          else ...[
            // Les 20 min offertes ne sont annoncées qu'à qui ne les a pas
            // encore utilisées (constaté sur le Samsung le 09/10/2026).
            if ((ConsultationScope.maybeReadOf(context)
                        ?.time
                        ?.firstFreeRemainingSeconds ??
                    1) >
                0)
              const _WelcomeBlock(),
            const SizedBox(height: 10),
            _OfferBlock(
              priceLabel: _priceLabel,
              controller: controller,
              guideName: guideName,
              distress: distress,
            ),
            const SizedBox(height: 6),
            if (!embedded) const _FreeOfferBlock(),
          ],
          const SizedBox(height: 24),
          _ExtraHourBlock(controller: controller),
          // Tous les tarifs au même endroit (onglet Tarifs, 14/10/2026).
          _PacksBlock(controller: controller),
          const SizedBox(height: 16),
          const ReadingsEntryCard(),
          const SizedBox(height: 20),
          const _LegalFooter(),
        ],
      ),
    );
  }
}

class _WelcomeBlock extends StatelessWidget {
  const _WelcomeBlock();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('premium-welcome-gift'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AuryelColors.gold.withValues(alpha: 0.16),
            AuryelColors.glassSurface,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '20 minutes de consultation offertes à ton arrivée',
            style: AuryelText.displaySerif(fontSize: 22, height: 1.15),
          ),
          const SizedBox(height: 5),
          Text(
            'Un cadeau commun à tous les nouveaux comptes',
            style: AuryelText.body(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
      ),
    );
  }
}

class _FreeOfferBlock extends StatelessWidget {
  const _FreeOfferBlock();

  @override
  Widget build(BuildContext context) {
    // Option gratuite volontairement discrète : un lien, pas une offre.
    return Center(
      key: const Key('premium-free-plan'),
      child: Column(
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(
              'Continuer gratuitement',
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          // Publicités coupées (`kAdsEnabled`) : le lien reste, sans mention.
          if (adsEnabled)
            Text(
              'Avec publicité : une publicité pour poser une question',
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 12,
                color: AuryelColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    super.key,
    required this.title,
    required this.price,
    required this.lines,
    required this.child,
    this.strikePrice,
    this.badge,
  });

  final String title;
  final String price;

  /// Ancien prix affiché barré devant [price] (offre exceptionnelle).
  final String? strikePrice;
  final String? badge;
  final List<String> lines;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Carte offre « verre doré » : voile or très léger, liseré or, lueur
    // violette (même famille que l'arche du guide).
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AuryelColors.gold.withValues(alpha: 0.12),
            AuryelColors.backgroundMid.withValues(alpha: 0.86),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AuryelColors.goldLight.withValues(alpha: 0.55),
        ),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.haloViolet.withValues(alpha: 0.45),
            blurRadius: 40,
            spreadRadius: -4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (badge != null) ...[
            Container(
              key: const Key('premium-offer-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                gradient: AuryelColors.goldMetalGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                badge!,
                style: AuryelText.body(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: AuryelColors.backgroundDeep,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(title, style: AuryelText.displaySerif(fontSize: 28)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              if (strikePrice != null) ...[
                Text(
                  strikePrice!,
                  key: const Key('premium-strike-price'),
                  style:
                      AuryelText.body(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AuryelColors.textMuted,
                      ).copyWith(
                        decoration: TextDecoration.lineThrough,
                        decorationColor: AuryelColors.textMuted,
                        decorationThickness: 2,
                      ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  price,
                  style: AuryelText.body(
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: AuryelColors.hairlineGold),
          const SizedBox(height: 12),
          for (final line in lines) ...[
            _OfferLine(line),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 4),
          SizedBox(width: double.infinity, child: child),
        ],
      ),
    );
  }
}

/// Rappel juridique de l'écran Premium + accès aux textes DANS l'app.
/// Ces boutons NE déclenchent aucun achat : ils ouvrent [LegalDocumentScreen].
class _LegalFooter extends StatelessWidget {
  const _LegalFooter();

  void _openDoc(BuildContext context, String title, String body) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LegalDocumentScreen(title: title, body: body),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('premium-legal-footer'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Auryel Premium', style: AuryelText.displaySerif(fontSize: 21)),
          const SizedBox(height: 6),
          const Divider(height: 1, color: AuryelColors.hairlineGold),
          const SizedBox(height: 12),
          Text(
            kIsWeb
                ? 'Abonnement mensuel à renouvellement automatique, payé sur '
                      'le site. Paiement sécurisé par Stripe : le prix est '
                      'celui indiqué sur la page de paiement avant validation. '
                      '4 h de consultation par mois, messages illimités '
                      'pendant le temps disponible. Résiliation à tout moment '
                      'avec « Gérer mon abonnement » ; l’abonnement reste '
                      'actif jusqu’à la fin de la période déjà payée. Détails '
                      'dans les Conditions Premium.'
                : 'Abonnement mensuel à renouvellement automatique via Google '
                      'Play ou l’App Store. Le prix est celui indiqué par le '
                      'Store avant l’achat. 4 h de consultation par mois, '
                      'messages illimités pendant le temps disponible. '
                      'Résiliation à tout moment depuis le Store. Restauration '
                      'des achats disponible ci-dessus. Détails dans les '
                      'Conditions Premium.',
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            kIsWeb
                ? 'Abonnement annuel : il se renouvelle automatiquement chaque '
                      'année, au prix indiqué sur la page de paiement Stripe. '
                      '4 h de consultation rechargées chaque mois pendant '
                      'l’année. Résiliable à tout moment avec « Gérer mon '
                      'abonnement » ; il reste actif jusqu’à la fin de '
                      'l’année déjà payée.'
                : 'Abonnement annuel : il se renouvelle automatiquement chaque '
                      'année via Google Play, au prix indiqué par le Store. 4 h '
                      'de consultation rechargées chaque mois pendant l’année. '
                      'Résiliable à tout moment dans Google Play → Abonnements '
                      '; il reste actif jusqu’à la fin de l’année déjà payée.',
            key: const Key('premium-legal-yearly'),
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Heure supplémentaire et packs de temps (3 h, 10 h) : achat '
            'unique, sans abonnement ni renouvellement. Le temps acheté '
            's’ajoute à ton solde.',
            key: const Key('premium-legal-packs'),
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _DocLink(
                label: 'Conditions Premium',
                onTap: () => _openDoc(
                  context,
                  'Conditions Auryel Premium',
                  kPremiumTermsInAppText,
                ),
              ),
              _DocLink(
                label: 'Politique de confidentialité',
                onTap: () => _openDoc(
                  context,
                  'Politique de confidentialité',
                  kPrivacyPolicyInAppText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DocLink extends StatelessWidget {
  const _DocLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          label,
          style: AuryelText.body(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AuryelColors.goldLight,
          ),
        ),
      ),
    );
  }
}

/// Utilisateur DÉJÀ Premium (source : backend). Aucun CTA d'achat.
class _ActiveBlock extends StatelessWidget {
  const _ActiveBlock({
    required this.timeLabel,
    required this.onManage,
    required this.onRestore,
  });

  final String? timeLabel;
  final VoidCallback onManage;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Premium actif',
          style: AuryelText.body(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AuryelColors.goldLight,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Temps disponible',
          style: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          timeLabel ?? '—',
          style: AuryelText.displaySerif(
            fontSize: 32,
            color: AuryelColors.goldLight,
          ),
        ),
        const SizedBox(height: 22),
        AuryelGoldButton(label: 'Gérer mon abonnement', onTap: onManage),
        const SizedBox(height: 10),
        if (onRestore != null)
          Center(
            child: TextButton(
              onPressed: onRestore,
              child: Text(
                'Restaurer mes achats',
                style: AuryelText.body(
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          kIsWeb
              ? 'Ton abonnement se renouvelle automatiquement. Tu peux le '
                    'résilier à tout moment avec « Gérer mon abonnement » ; '
                    'il reste actif jusqu’à la fin de la période déjà payée.'
              : 'Ton abonnement se renouvelle automatiquement chaque mois. '
                    'Tu peux le résilier à tout moment depuis Google Play ; il '
                    'reste actif jusqu’à la fin de la période déjà payée.',
          style: AuryelText.body(
            fontSize: 11.5,
            height: 1.4,
            color: AuryelColors.textMuted,
          ),
        ),
      ],
    );
  }
}

/// Utilisateur NON Premium : présentation de l'offre + tunnel d'achat.
class _OfferBlock extends StatelessWidget {
  const _OfferBlock({
    required this.priceLabel,
    required this.controller,
    this.guideName,
    this.distress = false,
  });

  final String priceLabel;
  final PurchaseController controller;
  final String? guideName;
  final bool distress;

  @override
  Widget build(BuildContext context) {
    final s = controller.state;
    // Prix barré + badge : jamais en détresse, et seulement face à un prix
    // Store réellement chargé en euros.
    final showOffer =
        !distress && showPremiumStrikePrice(controller.premiumProduct);
    return _PlanCard(
      key: const Key('premium-plan'),
      title: 'Auryel Premium',
      price: priceLabel,
      strikePrice: showOffer ? kPremiumStrikePriceLabel : null,
      badge: showOffer ? kPremiumOfferBadge : null,
      lines: [
        guideName == null
            ? '4 h de consultation par mois'
            : '4 h par mois avec $guideName',
        'Ton guide garde le fil de ton histoire',
        // Avantage seulement s'il y a des publicités en gratuit.
        if (adsEnabled) 'Sans publicité',
        kIsWeb
            ? 'Résiliable à tout moment en un clic'
            : 'Résiliable à tout moment depuis Google Play',
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!distress)
            Padding(
              key: const Key('premium-price-compare'),
              padding: const EdgeInsets.only(top: 2, bottom: 8),
              child: Text(
                'Chez un voyant, une demi-heure coûte souvent plus de 40 €. '
                'Ici, 4 h par mois pour moins de 2 € par semaine.',
                style: AuryelText.body(
                  fontSize: 12,
                  height: 1.4,
                  color: AuryelColors.textMuted,
                ),
              ),
            ),
          _StatusArea(state: s, errorCode: controller.errorCode),
          const SizedBox(height: 6),
          _PrimaryAction(controller: controller),
          if (controller.yearlyProduct != null &&
              controller.state != PurchaseState.active)
            _YearlyOption(controller: controller),
          if (kIsWeb)
            const WebSecurePaymentNote()
          else
            TextButton(
              onPressed: controller.canRestore
                  ? controller.restorePurchases
                  : null,
              child: const Text('Restaurer mes achats'),
            ),
        ],
      ),
    );
  }
}

/// Version web : mention du prestataire de paiement sous l'offre.
class WebSecurePaymentNote extends StatelessWidget {
  const WebSecurePaymentNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: const Key('web-stripe-note'),
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const PhosphorIcon(
            PhosphorIconsRegular.lock,
            size: 14,
            color: AuryelColors.textMuted,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'Paiement sécurisé par Stripe',
              style: AuryelText.body(
                fontSize: 12,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OfferLine extends StatelessWidget {
  const _OfferLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2, right: 10),
          child: PhosphorIcon(
            PhosphorIconsBold.check,
            size: 15,
            color: AuryelColors.goldLight,
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: AuryelText.body(
              fontSize: 13.5,
              color: AuryelColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Message + éventuel indicateur de progression selon [PurchaseState].
class _StatusArea extends StatelessWidget {
  const _StatusArea({required this.state, this.errorCode});

  final PurchaseState state;
  final String? errorCode;

  ({String message, bool busy}) get _content => switch (state) {
    PurchaseState.loadingProducts => (
      message: 'Chargement de l’offre…',
      busy: true,
    ),
    PurchaseState.productsUnavailable => (
      message: 'L’abonnement n’est pas encore disponible.',
      busy: false,
    ),
    PurchaseState.storeUnavailable => (
      message: kIsWeb
          ? 'Le paiement sur le web arrive bientôt.'
          : 'Le service d’achat est temporairement indisponible.',
      busy: false,
    ),
    PurchaseState.purchasing => (message: 'Ouverture du paiement…', busy: true),
    PurchaseState.pendingStore => (
      message: 'Achat en attente de confirmation.',
      busy: true,
    ),
    PurchaseState.verifying => (
      message: 'Vérification de ton abonnement…',
      busy: true,
    ),
    PurchaseState.verifyRetryable => (
      message:
          'La vérification n’a pas abouti. Ton achat est conservé — réessaie.',
      busy: false,
    ),
    PurchaseState.verifyFatal => (
      message:
          'Ton achat n’a pas pu être validé. Contacte le support si le '
          'problème persiste.',
      busy: false,
    ),
    PurchaseState.requiresAuthentication => (
      message: 'Reconnecte-toi pour finaliser ton abonnement.',
      busy: false,
    ),
    PurchaseState.active => (message: 'Premium est activé.', busy: false),
    PurchaseState.storeError => (
      message: kIsWeb
          ? webCheckoutErrorMessage(errorCode) ??
                'Le paiement n’a pas pu s’ouvrir. Réessaie.'
          : 'Une erreur est survenue avec le magasin. Réessaie.',
      busy: false,
    ),
    // idle / canceled : aucun message alarmant.
    PurchaseState.idle || PurchaseState.canceled => (message: '', busy: false),
  };

  @override
  Widget build(BuildContext context) {
    final c = _content;
    if (c.message.isEmpty) return const SizedBox.shrink();
    final isSuccess = state == PurchaseState.active;
    return Row(
      children: [
        if (c.busy) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            c.message,
            style: AuryelText.body(
              fontSize: 13,
              color: isSuccess
                  ? AuryelColors.goldLight
                  : AuryelColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

/// Achat « 1 heure supplémentaire » (consommable, RÉPÉTABLE). Visible pour
/// tous — abonné ou non. Le crédit de 3600 s est décidé par le serveur ; ici
/// on n'affiche qu'un état. Le prix vient de `ProductDetails.price` (« 1,99 € »
/// est un repli).
class _ExtraHourBlock extends StatelessWidget {
  const _ExtraHourBlock({required this.controller});

  final PurchaseController controller;

  /// Prix STORE uniquement (régionalisé, autoritaire). Aucun prix inventé si
  /// le produit n'est pas chargé — le « 1,99 € » de référence vit dans les
  /// Conditions Premium.
  String? get _price {
    final p = controller.extraHourProduct?.price;
    return (p != null && p.isNotEmpty) ? p : null;
  }

  ({String message, bool busy})? get _status => switch (controller
      .extraHourState) {
    ExtraHourPurchaseState.purchasing => (
      message: 'Ouverture du paiement…',
      busy: true,
    ),
    ExtraHourPurchaseState.pendingStore => (
      message: 'Achat en attente de confirmation.',
      busy: true,
    ),
    ExtraHourPurchaseState.verifying => (
      message: 'Validation de ton achat…',
      busy: true,
    ),
    ExtraHourPurchaseState.credited => (
      message: 'Ton temps de consultation a bien été ajouté.',
      busy: false,
    ),
    ExtraHourPurchaseState.alreadyCredited => (
      message: 'Cet achat a déjà été crédité — ton temps est à jour.',
      busy: false,
    ),
    ExtraHourPurchaseState.verifyRetryable => (
      message:
          'La validation n’a pas abouti. Ton achat est conservé — réessaie.',
      busy: false,
    ),
    ExtraHourPurchaseState.verifyFatal => (
      message:
          'Ton achat n’a pas pu être validé. Contacte le support si le '
          'problème persiste.',
      busy: false,
    ),
    ExtraHourPurchaseState.requiresAuthentication => (
      message: 'Reconnecte-toi pour finaliser ton achat.',
      busy: false,
    ),
    ExtraHourPurchaseState.storeError => (
      message: kIsWeb
          ? webCheckoutErrorMessage(controller.extraHourError) ??
                'Le paiement n’a pas pu s’ouvrir. Réessaie.'
          : 'Une erreur est survenue avec le magasin. Réessaie.',
      busy: false,
    ),
    ExtraHourPurchaseState.unavailable => (
      message:
          'L’achat d’une heure supplémentaire n’est pas disponible pour '
          'le moment.',
      busy: false,
    ),
    ExtraHourPurchaseState.idle || ExtraHourPurchaseState.canceled => null,
  };

  @override
  Widget build(BuildContext context) {
    final s = controller.extraHourState;
    final status = _status;
    final unavailable =
        s == ExtraHourPurchaseState.unavailable ||
        controller.extraHourProduct == null;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        border: Border.all(color: AuryelColors.hairlineGold),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1 heure supplémentaire',
            style: AuryelText.displaySerif(
              fontSize: 22,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ajoute 1 heure de consultation à ton temps disponible. Achat '
            'unique, renouvelable autant de fois que tu veux.',
            style: AuryelText.body(
              fontSize: 12,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
          if (_price != null) ...[
            const SizedBox(height: 12),
            Text(
              _price!,
              style: AuryelText.body(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
          if (status != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (status.busy) ...[
                  const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    status.message,
                    style: AuryelText.body(
                      fontSize: 12.5,
                      color: s == ExtraHourPurchaseState.credited
                          ? AuryelColors.goldLight
                          : AuryelColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (s == ExtraHourPurchaseState.verifyRetryable)
            AuryelGoldButton(
              label: 'Réessayer',
              onTap: controller.retryExtraHourVerification,
            )
          else
            AuryelGoldButton(
              label: 'Ajouter 1 heure',
              enabled: !unavailable && controller.canBuyExtraHour,
              onTap: controller.buyExtraHour,
            ),
        ],
      ),
    );
  }
}

/// Bouton principal : « S'abonner », ou « Réessayer » quand la vérification
/// est récupérable.
class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.state == PurchaseState.active) {
      return const SizedBox.shrink();
    }
    if (controller.state == PurchaseState.verifyRetryable) {
      return AuryelGoldButton(
        label: 'Réessayer',
        onTap: controller.retryVerification,
      );
    }
    // Offre non chargée (Google Play n'a pas répondu, réseau coupé) : on
    // propose de recharger au lieu d'un bouton grisé (10/11/2026).
    if (!kIsWeb &&
        (controller.state == PurchaseState.productsUnavailable ||
            controller.state == PurchaseState.storeUnavailable)) {
      return AuryelGoldButton(
        key: const Key('premium-reload-products'),
        label: 'Réessayer',
        onTap: controller.loadProducts,
      );
    }
    return AuryelGoldButton(
      label: 'S’abonner',
      enabled: controller.canBuy,
      onTap: controller.buyPremium,
    );
  }
}

/// Option annuelle (11/10/2026) : prix Store, équivalent mensuel et remise
/// calculée sur le prix mensuel réel.
class _YearlyOption extends StatelessWidget {
  const _YearlyOption({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    final yearly = controller.yearlyProduct!;
    final monthly = controller.premiumProduct;
    final perMonth = yearlyMonthlyEquivalent(yearly);
    int? saving;
    if (monthly != null && monthly.rawPrice > 0 && yearly.rawPrice > 0) {
      final pct = 100 - (yearly.rawPrice / (monthly.rawPrice * 12) * 100);
      if (pct >= 5) saving = pct.round();
    }
    return Container(
      key: const Key('premium-yearly'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Annuel · ${yearly.price}/an',
                  style: AuryelText.body(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.textCream,
                  ),
                ),
              ),
              if (saving != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: AuryelColors.goldMetalGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '-$saving %',
                    style: AuryelText.body(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AuryelColors.backgroundDeep,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            [
              if (perMonth != null) 'soit $perMonth',
              '4 h chaque mois pendant 12 mois',
            ].join(' · '),
            style: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('premium-yearly-buy'),
            onPressed: controller.canBuy
                ? () => controller.buyPremium(yearly: true)
                : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: AuryelColors.goldLight,
              side: const BorderSide(color: AuryelColors.gold),
              shape: const StadiumBorder(),
            ),
            child: const Text('Choisir l’annuel'),
          ),
        ],
      ),
    );
  }
}

/// Packs de minutes (11/10/2026), affichés seulement s'ils existent dans le
/// Store. Même suivi d'état que l'heure supplémentaire.
class _PacksBlock extends StatelessWidget {
  const _PacksBlock({required this.controller});

  final PurchaseController controller;

  static const _packs = [
    (kPack3hProductId, '3 heures de consultation'),
    (kPack10hProductId, '10 heures de consultation'),
  ];

  @override
  Widget build(BuildContext context) {
    final available = [
      for (final (id, label) in _packs)
        if (controller.packProduct(id) != null)
          (id, label, controller.packProduct(id)!),
    ];
    if (available.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (id, label, product) in available)
          Container(
            key: Key('pack-$id'),
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            decoration: BoxDecoration(
              color: AuryelColors.glassSurface,
              border: Border.all(color: AuryelColors.hairlineGold),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: AuryelText.body(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        product.price,
                        style: AuryelText.body(
                          fontSize: 13,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: () => controller.buyConsumable(id),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AuryelColors.goldLight,
                    side: const BorderSide(color: AuryelColors.gold),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Acheter'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
