import '../analytics/journey.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../config/app_mode.dart';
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
import '../widgets/restauration_info.dart';
import '../widgets/tableau_tarifs.dart';
import 'legal_document_screen.dart';
import 'readings_screen.dart' show ReadingsEntryCard;
import '../widgets/icones_gravees.dart';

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
                'Continuer ma consultation',
                style: AuryelText.displaySerif(fontSize: 26),
              ),
              const SizedBox(height: 2),
              Text(
                'Ajoute une consultation en un toucher.',
                style: AuryelText.body(
                  fontSize: 13,
                  color: AuryelColors.textMuted,
                ),
              ),
              const SizedBox(height: 10),
              _ConsultationBlock(controller: controller),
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
                  child: const Text('Voir Premium : 100 réponses par mois'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Feuille « Continuer avec [guideName] » (12/11/2026, Nathanyel) : ouverte
/// par-dessus la conversation quand les réponses sont terminées. Deux choix :
/// une consultation (sans abonnement), puis Premium détaillé ; le reste dans
/// « Toutes les formules ». Elle se ferme d'elle-même dès qu'un achat est
/// confirmé et renvoie `true` : la conversation reprend aussitôt.
/// Jamais en détresse : ne s'ouvre pas.
Future<bool> showContinueSheet(
  BuildContext context, {
  required String guideName,
  bool questionKept = false,
}) async {
  final consultation = ConsultationScope.maybeReadOf(context);
  if (consultation?.distress ?? false) return false;
  final controller = PurchaseScope.maybeOf(context);
  if (controller == null) {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PremiumScreen()));
    return false;
  }
  final isPremium = consultation?.quota?.isPremium ?? false;
  final navigator = Navigator.of(context);
  final achete = await showModalBottomSheet<bool>(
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
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
        ),
        child: _ContinueSheetBody(
          controller: controller,
          guideName: guideName,
          questionKept: questionKept,
          isPremium: isPremium,
          onAllPlans: () {
            Navigator.of(sheetContext).pop(false);
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const PremiumScreen()),
            );
          },
        ),
      ),
    ),
  );
  return achete ?? false;
}

class _ContinueSheetBody extends StatefulWidget {
  const _ContinueSheetBody({
    required this.controller,
    required this.guideName,
    required this.questionKept,
    required this.isPremium,
    required this.onAllPlans,
  });

  final PurchaseController controller;
  final String guideName;
  final bool questionKept;
  final bool isPremium;
  final VoidCallback onAllPlans;

  @override
  State<_ContinueSheetBody> createState() => _ContinueSheetBodyState();
}

class _ContinueSheetBodyState extends State<_ContinueSheetBody> {
  late ExtraHourPurchaseState _consommable;
  late PurchaseState _abonnement;
  bool _ferme = false;

  @override
  void initState() {
    super.initState();
    // États de départ : seul un achat confirmé PENDANT la feuille la ferme.
    _consommable = widget.controller.extraHourState;
    _abonnement = widget.controller.state;
    widget.controller.addListener(_surAchat);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_surAchat);
    super.dispose();
  }

  void _surAchat() {
    final c = widget.controller.extraHourState;
    final a = widget.controller.state;
    final consommableAjoute =
        c != _consommable &&
        (c == ExtraHourPurchaseState.credited ||
            c == ExtraHourPurchaseState.alreadyCredited);
    final premiumActif = a != _abonnement && a == PurchaseState.active;
    _consommable = c;
    _abonnement = a;
    if ((consommableAjoute || premiumActif) && !_ferme && mounted) {
      _ferme = true;
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final name = widget.guideName;
    return ListenableBuilder(
      listenable: controller,
      builder: (_, _) => ListView(
        key: const Key('continue-sheet'),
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
            'Continuer avec $name',
            style: AuryelText.displaySerif(fontSize: 26),
          ),
          const SizedBox(height: 4),
          Text(
            widget.questionKept
                ? 'Ta question est gardée. $name y répond dès que tu as '
                      'choisi.'
                : '$name garde le fil de ton histoire.',
            key: const Key('continue-sheet-sous-titre'),
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
          ),
          const SizedBox(height: 14),
          _ConsultationBlock(
            controller: controller,
            titre: '1 consultation',
            sousTitre: pourIphone(
              '20 réponses de $name et 1 tirage offert. Sans abonnement.',
              '20 réponses de $name et 1 expérience offerte. Sans '
                  'abonnement.',
            ),
          ),
          if (widget.isPremium)
            _PacksBlock(controller: controller)
          else ...[
            const SizedBox(height: 14),
            _OfferBlock(controller: controller),
          ],
          const SizedBox(height: 6),
          TextButton(
            key: const Key('continue-sheet-toutes-formules'),
            onPressed: widget.onAllPlans,
            child: Text(
              'Toutes les formules',
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ExtraHourPurchaseScreen extends StatelessWidget {
  const ExtraHourPurchaseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = PurchaseScope.of(context);
    return PremiumPageScaffold(
      title: 'Ajouter une consultation',
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => ListView(
            children: [
              _ConsultationBlock(controller: controller),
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
          // Étape 5 (11/11/2026, maquette écran 5) : Premium (offre du 1er
          // mois si Google la propose), une seule consultation, puis les
          // autres formules. Plus aucune mention d'heures.
          if (!isPremium && guideName != null) ...[
            Text(
              '$guideName garde le fil de ton histoire.',
              key: const Key('premium-sous-titre'),
              style: AuryelText.bodySecondary(),
            ),
            const SizedBox(height: 16),
          ],
          // 19/11/2026 (Nathanyel) : le tableau des formules en premier,
          // avec le prix et un bouton sous chaque colonne.
          if (!distress && !isPremium) ...[
            TableauTarifs(
              controller: controller,
              onGratuit: () {
                final nav = MainNavScope.maybeOf(context);
                if (!embedded) Navigator.of(context).maybePop();
                nav?.goToTab(kTabConsultation);
              },
              onExperiences: () {
                final nav = MainNavScope.maybeOf(context);
                if (!embedded) Navigator.of(context).maybePop();
                nav?.goToTab(kTabExplorer);
              },
            ),
            const SizedBox(height: 20),
          ],
          if (isPremium)
            _ActiveBlock(
              timeLabel: timeLabel,
              onManage: () => _manage(context),
              // Web : rien à restaurer (achats Stripe connus du serveur).
              onRestore: !kIsWeb && controller.canRestore
                  ? controller.restorePurchases
                  : null,
              restoreInfo: RestaurationInfo(controller: controller),
            )
          else
            _OfferBlock(controller: controller),
          const SizedBox(height: 14),
          _ConsultationBlock(controller: controller),
          _AutresFormules(controller: controller, isPremium: isPremium),
          // 18/11/2026 : tableau des formules (jamais en détresse). Abonné :
          // il reste ici, sous son offre.
          if (!distress && isPremium) ...[
            const SizedBox(height: 16),
            TableauTarifs(
              controller: controller,
              isPremium: true,
              onExperiences: () =>
                  MainNavScope.maybeOf(context)?.goToTab(kTabExplorer),
            ),
          ],
          const SizedBox(height: 16),
          const ReadingsEntryCard(),
          const SizedBox(height: 20),
          // Annuel : mentionné seulement s'il existe dans le Store.
          _LegalFooter(annuel: controller.yearlyProduct != null),
        ],
      ),
    );
  }
}

class _LegalFooter extends StatelessWidget {
  const _LegalFooter({this.annuel = false});

  /// L'abonnement annuel existe dans le Store (sinon, pas de mention).
  final bool annuel;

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
                ? coachText(
                    'Abonnement mensuel à renouvellement automatique, payé sur '
                    'le site. Paiement sécurisé par Stripe : le prix est '
                    'celui indiqué sur la page de paiement avant validation '
                    '(le premier mois peut être proposé à prix réduit). '
                    'Chaque mois : 100 réponses de ton guide, utilisables en '
                    'plusieurs fois, et chaque tirage écrit par ton guide une fois par jour. '
                    'Résiliation à tout moment avec « Gérer mon abonnement » '
                    '; l’abonnement reste actif jusqu’à la fin du mois déjà '
                    'payé. Détails dans les Conditions Premium.',
                  )
                : coachText(
                    'Abonnement mensuel à renouvellement automatique via '
                    '$storeName, '
                    'au prix indiqué par le Store avant '
                    'l’achat (le premier mois peut être proposé à prix '
                    'réduit). Chaque mois : 100 réponses de ton guide, '
                    'utilisables en plusieurs fois, et chaque ${pourIphone('tirage écrit', 'expérience écrite')} par ton guide une fois '
                    'par jour. Résiliation à tout moment depuis le Store ; '
                    'l’abonnement reste actif jusqu’à la fin du mois déjà '
                    'payé. Restauration des achats disponible ci-dessus. '
                    'Détails dans les Conditions Premium.',
                  ),
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.5,
              color: AuryelColors.textMuted,
            ),
          ),
          if (annuel) ...[
            const SizedBox(height: 6),
            Text(
              kIsWeb
                  ? 'Abonnement annuel : il se renouvelle automatiquement chaque '
                        'année, au prix indiqué sur la page de paiement Stripe. '
                        '100 réponses chaque mois pendant l’année. '
                        'Résiliable à tout moment avec « Gérer mon '
                        'abonnement » ; il reste actif jusqu’à la fin de '
                        'l’année déjà payée.'
                  : 'Abonnement annuel : il se renouvelle automatiquement chaque '
                        'année via $storeName, au prix indiqué par le Store. '
                        '100 réponses chaque mois pendant l’année. '
                        'Résiliable à tout moment dans $storeSubscriptionsPath '
                        '; il reste actif jusqu’à la fin de l’année déjà payée.',
              key: const Key('premium-legal-yearly'),
              style: AuryelText.body(
                fontSize: 10.5,
                height: 1.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            pourIphone(
              'Consultation à l’unité (20 réponses et 1 tirage offert), pack '
                  'de 3 consultations (60 réponses et 3 tirages offerts) et '
                  'tirage à l’unité : achat unique, sans abonnement ni '
                  'renouvellement, au prix indiqué par le Store. Les réponses '
                  'et les tirages achetés s’ajoutent à ton compte, sans date '
                  'limite.',
              'Échange à l’unité (20 réponses et 1 expérience offerte), pack '
                  'de 3 échanges (60 réponses et 3 expériences offertes) et '
                  'expérience à l’unité : achat unique, sans abonnement ni '
                  'renouvellement, au prix indiqué par le Store. Les réponses '
                  'et les expériences achetées s’ajoutent à ton compte, sans '
                  'date limite.',
            ),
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
                  texteLegal(kPremiumTermsInAppText),
                ),
              ),
              _DocLink(
                label: 'Politique de confidentialité',
                onTap: () => _openDoc(
                  context,
                  'Politique de confidentialité',
                  texteLegal(kPrivacyPolicyInAppText),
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
    this.restoreInfo,
  });

  final String? timeLabel;
  final VoidCallback onManage;
  final VoidCallback? onRestore;
  final Widget? restoreInfo;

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
          'Disponible',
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
        if (onRestore != null && restoreInfo != null) restoreInfo!,
        const SizedBox(height: 12),
        Text(
          kIsWeb
              ? 'Ton abonnement se renouvelle automatiquement. Tu peux le '
                    'résilier à tout moment avec « Gérer mon abonnement » ; '
                    'il reste actif jusqu’à la fin de la période déjà payée.'
              : 'Ton abonnement se renouvelle automatiquement chaque mois. '
                    'Tu peux le résilier à tout moment depuis $storeName ; il '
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
  const _OfferBlock({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    final offre = controller.offreMensuelle;
    // Audit C44 : sans réponse du magasin, aucun montant écrit en dur.
    final mensuel = offre?.prixMensuel;
    final premier = offre?.prixPremierMois;
    return Container(
      key: const Key('premium-plan'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 12/11/2026 : on nomme la formule avant son prix.
          Text(
            'Auryel Premium',
            key: const Key('premium-titre-formule'),
            style: AuryelText.body(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 6),
          if (premier != null)
            Text(
              'Premier mois',
              key: const Key('premium-premier-mois'),
              style: AuryelText.body(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AuryelColors.goldLight,
              ),
            ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: premier ?? mensuel ?? kPrixMagasinIndisponible,
                  style: AuryelText.displaySerif(
                    fontSize: (premier ?? mensuel) == null ? 20 : 36,
                    color: AuryelColors.goldLight,
                  ),
                ),
                TextSpan(
                  text: mensuel == null
                      ? ''
                      : premier != null
                      ? '  puis $mensuel / mois'
                      : ' / mois',
                  style: AuryelText.body(
                    fontSize: 14,
                    color: AuryelColors.textCream,
                  ),
                ),
              ],
            ),
            key: const Key('premium-prix'),
          ),
          const SizedBox(height: 10),
          // 12/11/2026 (Nathanyel) : dire exactement à quoi on a droit. Le
          // ciel, la carte et la pensée du jour sont offerts à tous.
          _OfferLine(
            coachText(
              '100 réponses chaque mois, avec le guide de '
              'ton choix',
            ),
          ),
          const SizedBox(height: 6),
          _OfferLine(
            coachText(
              pourIphone(
                'Chaque tirage écrit par ton guide, une fois par jour : tarot, '
                    'main, marc de café, rêves, compatibilité, boule de cristal',
                'Chaque expérience écrite par ton coach, une fois par jour : '
                    'cartes de réflexion, rêves, relation',
              ),
            ),
          ),
          const SizedBox(height: 6),
          _OfferLine(
            kIsWeb
                ? 'Sans engagement : résiliable à tout moment en un clic'
                : 'Sans engagement : résiliable en deux appuis dans '
                      '$storeCancelPlace',
          ),
          const SizedBox(height: 12),
          _StatusArea(state: controller.state, errorCode: controller.errorCode),
          const SizedBox(height: 6),
          _PrimaryAction(controller: controller),
          const SizedBox(height: 8),
          Text(
            mensuel == null
                ? 'Renouvellement automatique chaque mois.'
                : premier != null
                ? 'Renouvellement automatique à $mensuel/mois après le '
                      'premier mois.'
                : 'Renouvellement automatique à $mensuel/mois.',
            key: const Key('premium-renouvellement'),
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 11.5,
              color: AuryelColors.textMuted,
            ),
          ),
          if (kIsWeb)
            const WebSecurePaymentNote()
          else
            TextButton(
              onPressed: controller.canRestore
                  ? controller.restorePurchases
                  : null,
              child: Text(
                'Restaurer mes achats',
                style: AuryelText.body(
                  fontSize: 14,
                  color: AuryelColors.textSecondary,
                ),
              ),
            ),
          if (!kIsWeb) RestaurationInfo(controller: controller),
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
          const IconeGravee(
            IconeAuryel.cadenas,
            taille: 14,
            couleur: AuryelColors.textMuted,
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
      message: messageAchatNonValide(errorCode),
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

/// « Une seule consultation ? » (11/11/2026, étape 5) : 20 réponses sans
/// abonnement, consommable répétable. Le crédit est décidé par le serveur ;
/// prix du Store uniquement.
class _ConsultationBlock extends StatelessWidget {
  const _ConsultationBlock({
    required this.controller,
    this.titre = 'Une seule consultation ?',
    this.sousTitre,
  });

  final PurchaseController controller;
  final String titre;
  final String? sousTitre;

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
      message: 'C’est ajouté : tu peux continuer ta consultation.',
      busy: false,
    ),
    ExtraHourPurchaseState.alreadyCredited => (
      message: 'Cet achat a déjà été ajouté.',
      busy: false,
    ),
    ExtraHourPurchaseState.verifyRetryable => (
      message:
          'La validation n’a pas abouti. Ton achat est conservé — réessaie.',
      busy: false,
    ),
    ExtraHourPurchaseState.verifyFatal => (
      message: messageAchatNonValide(controller.extraHourError),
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
    ExtraHourPurchaseState.unavailable ||
    ExtraHourPurchaseState.idle ||
    ExtraHourPurchaseState.canceled => null,
  };

  @override
  Widget build(BuildContext context) {
    final product = controller.packProduct(kConsultationProductId);
    final s = controller.extraHourState;
    final busy =
        s == ExtraHourPurchaseState.purchasing ||
        s == ExtraHourPurchaseState.pendingStore ||
        s == ExtraHourPurchaseState.verifying;
    final status = _status;
    final achetable = product != null && !busy;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: const Key('tarifs-consultation-acheter'),
        borderRadius: BorderRadius.circular(20),
        onTap: achetable
            ? () => controller.buyConsumable(kConsultationProductId)
            : null,
        child: Container(
          key: const Key('tarifs-consultation'),
          padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
          decoration: BoxDecoration(
            color: AuryelColors.glassSurface,
            border: Border.all(color: AuryelColors.hairlineGold),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titre,
                          style: AuryelText.body(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.textCream,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sousTitre ??
                              pourIphone(
                                '20 réponses et 1 tirage offert, sans '
                                    'abonnement',
                                '20 réponses et 1 expérience offerte, sans '
                                    'abonnement',
                              ),
                          style: AuryelText.body(
                            fontSize: 12.5,
                            color: AuryelColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (product != null)
                    Text(
                      product.price,
                      key: const Key('tarifs-consultation-prix'),
                      style: AuryelText.body(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                ],
              ),
              if (status != null) ...[
                const SizedBox(height: 10),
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
              if (s == ExtraHourPurchaseState.verifyRetryable) ...[
                const SizedBox(height: 10),
                _BoutonSecondaire(
                  label: 'Réessayer',
                  onPressed: controller.retryExtraHourVerification,
                ),
              ] else if (product == null && !kIsWeb) ...[
                const SizedBox(height: 10),
                _BoutonSecondaire(
                  key: const Key('tarifs-consultation-recharger'),
                  label: 'Réessayer',
                  onPressed: controller.loadProducts,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bouton secondaire (contour doré, police Auryel).
class _BoutonSecondaire extends StatelessWidget {
  const _BoutonSecondaire({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: AuryelColors.goldLight,
      side: const BorderSide(color: AuryelColors.gold),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    ),
    child: Text(
      label,
      style: AuryelText.body(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AuryelColors.goldLight,
      ),
    ),
  );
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
        key: const Key('premium-retry-verify'),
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
      key: const Key('premium-continuer'),
      label: 'Continuer avec Premium',
      enabled: controller.canBuy,
      onTap: controller.buyPremium,
    );
  }
}

/// « Voir les autres formules » (11/11/2026) : pack de 3 consultations et
/// abonnement annuel, repliés par défaut.
class _AutresFormules extends StatefulWidget {
  const _AutresFormules({required this.controller, required this.isPremium});

  final PurchaseController controller;
  final bool isPremium;

  @override
  State<_AutresFormules> createState() => _AutresFormulesState();
}

class _AutresFormulesState extends State<_AutresFormules> {
  bool _ouvert = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final annuel =
        !widget.isPremium &&
        c.yearlyProduct != null &&
        c.state != PurchaseState.active;
    final pack = c.packProduct(kPack3ConsultationsProductId) != null;
    if (!annuel && !pack) return const SizedBox(height: 4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          key: const Key('tarifs-autres-formules'),
          onPressed: () => setState(() => _ouvert = !_ouvert),
          child: Text(
            _ouvert
                ? 'Masquer les autres formules'
                : 'Voir les autres formules',
            style: AuryelText.body(fontSize: 14, color: AuryelColors.goldLight),
          ),
        ),
        if (_ouvert) ...[
          _PacksBlock(controller: c),
          if (annuel) _YearlyOption(controller: c),
        ],
      ],
    );
  }
}

/// Abonnement annuel : prix Store et équivalent mensuel (pas de remise
/// calculée ni de badge).
class _YearlyOption extends StatelessWidget {
  const _YearlyOption({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    final yearly = controller.yearlyProduct!;
    final perMonth = yearlyMonthlyEquivalent(yearly);
    return Container(
      key: const Key('premium-yearly'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Annuel · ${yearly.price}/an',
                  style: AuryelText.body(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    '100 réponses par mois',
                    if (perMonth != null) 'soit $perMonth',
                  ].join(' · '),
                  style: AuryelText.body(
                    fontSize: 12.5,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _BoutonSecondaire(
            key: const Key('premium-yearly-buy'),
            label: 'Choisir',
            onPressed: controller.canBuy
                ? () => controller.buyPremium(yearly: true)
                : null,
          ),
        ],
      ),
    );
  }
}

/// Pack de 3 consultations (60 réponses), affiché seulement s'il existe dans
/// le Store. Même suivi d'état que la consultation à l'unité.
class _PacksBlock extends StatelessWidget {
  const _PacksBlock({required this.controller});

  final PurchaseController controller;

  @override
  Widget build(BuildContext context) {
    final product = controller.packProduct(kPack3ConsultationsProductId);
    if (product == null) return const SizedBox.shrink();
    return Container(
      key: const Key('pack-$kPack3ConsultationsProductId'),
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
                  '3 consultations · ${product.price}',
                  style: AuryelText.body(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  pourIphone(
                    '60 réponses et 3 tirages offerts, sans abonnement',
                    '60 réponses et 3 expériences offertes, sans abonnement',
                  ),
                  style: AuryelText.body(
                    fontSize: 12.5,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _BoutonSecondaire(
            key: const Key('pack-acheter'),
            label: 'Choisir',
            onPressed: () =>
                controller.buyConsumable(kPack3ConsultationsProductId),
          ),
        ],
      ),
    );
  }
}
