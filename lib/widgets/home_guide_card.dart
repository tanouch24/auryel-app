import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/api_client.dart';
import '../data/consultation.dart';
import '../data/portrait_variant.dart';
import '../data/streak_sync.dart';
import '../screens/adult_gate.dart';
import '../screens/chat_screen.dart' show ChatScreen;
import '../screens/onboarding/email_auth_screen.dart';
import '../screens/premium_screen.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/unread_controller.dart';
import '../theme/auryel_theme.dart';
import 'advisors_carousel.dart' show AdvisorInfo;
import 'gold_button.dart';
import 'home_consult_sections.dart' show hasWelcomeTime;
import 'main_nav_scope.dart';
import 'premium_decor.dart';
import '../config/app_mode.dart';

/// Ouvre la discussion avec le guide attribué (même chemin que l'onglet
/// Consultation) : le fil existant s'il y en a un, sinon `POST /open` (ne
/// consomme aucun temps). [initialMessage] reste un BROUILLON dans le champ :
/// jamais envoyé automatiquement.
Future<void> openGuideChat(
  BuildContext context, {
  required AdvisorInfo advisor,
  String? initialMessage,
}) async {
  final controller = ConsultationScope.maybeReadOf(context);
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final portraitVariantId = portraitVariantFor(advisor.guideKey, null)?.id;
  ConsultationSummaryDto? known;
  for (final c in controller?.consultations ?? const []) {
    if (c.advisorId == advisor.guideKey) {
      known = c;
      break;
    }
  }
  if (known != null || controller == null) {
    unawaited(UnreadScope.maybeReadOf(context)?.markRead('consultation'));
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          consultationId: known?.id,
          advisor: advisor,
          portraitVariantId: portraitVariantId,
          initialMessage: initialMessage,
        ),
      ),
    );
    return;
  }
  try {
    final dto = await controller.openAdvisor(advisor.guideKey);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          consultationId: dto.id,
          advisor: advisor,
          portraitVariantId: portraitVariantId,
          initialMessage: initialMessage,
        ),
      ),
    );
  } on ApiUnauthorizedException {
    if (!context.mounted) return;
    await AuthScope.of(context).invalidateSession();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const EmailAuthScreen()),
      (route) => false,
    );
  } on ApiForbiddenException catch (e) {
    final code = e.code ?? e.body['error']?.toString();
    if (code == kMinorDeclaredCode) return;
    if (code == 'age_verification_required' || code == 'adult_required') {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const AdultGate(forceServerCheck: true),
        ),
        (route) => false,
      );
    } else {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Connexion impossible — réessaie.')),
      );
    }
  } catch (_) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('Connexion impossible — réessaie.')),
    );
  }
}

/// « il y a 5 min », « il y a 2 h », « hier »… (heure du téléphone).
String guideRelativeTime(DateTime at, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final d = n.difference(at.toLocal());
  if (d.inMinutes < 1) return 'à l’instant';
  if (d.inMinutes < 60) return 'il y a ${d.inMinutes} min';
  if (d.inHours < 24) return 'il y a ${d.inHours} h';
  if (d.inDays < 2) return 'hier';
  return 'il y a ${d.inDays} jours';
}

/// Carte du guide, cœur de l'accueil (22/10/2026) : portrait, prénom,
/// statut vivant (« t'a écrit il y a 5 min » / « disponible »), DERNIER
/// message du fil en aperçu, badge doré des messages non lus et grand bouton
/// « Répondre à … ». Sans discussion : « … t'attend » (les thèmes sont sous
/// la carte et ouvrent la discussion avec le champ prérempli).
///
/// Se met à jour seule : compteur de non-lus (notification reçue au premier
/// plan, retour au premier plan), liste des fils (`/list`), retour sur
/// l'onglet Accueil et retour de la discussion.
class HomeGuideCard extends StatefulWidget {
  const HomeGuideCard({
    super.key,
    required this.advisor,
    required this.portraitAsset,
    this.guideLabel = 'TON GUIDE',
  });

  final AdvisorInfo advisor;
  final String portraitAsset;

  /// Surtitre (« TON GUIDE » ; le mode Bien-être peut passer son libellé).
  final String guideLabel;

  @override
  State<HomeGuideCard> createState() => _HomeGuideCardState();
}

enum _Thread { unknown, empty, active }

class _HomeGuideCardState extends State<HomeGuideCard>
    with WidgetsBindingObserver {
  ConsultationController? _consultation;
  UnreadController? _unread;
  int _lastUnread = -1;
  int? _lastTab;
  String? _signature;
  bool _loading = false;
  bool _reloadQueued = false;

  _Thread _thread = _Thread.unknown;
  ConsultationMessageDto? _last;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final consultation = ConsultationScope.maybeReadOf(context);
    if (!identical(consultation, _consultation)) {
      _consultation?.removeListener(_onListChanged);
      _consultation = consultation?..addListener(_onListChanged);
      _scheduleReload();
    }
    final unread = UnreadScope.maybeReadOf(context);
    if (!identical(unread, _unread)) {
      _unread?.removeListener(_onUnreadChanged);
      _unread = unread?..addListener(_onUnreadChanged);
      _lastUnread = unread?.consultation ?? -1;
    }
    // Onglets toujours montés : on se resynchronise à chaque retour sur
    // l'Accueil (le guide a pu écrire pendant ce temps).
    final tab = MainNavScope.maybeOf(context)?.currentIndex;
    if (tab != null && tab != _lastTab) {
      final back = _lastTab != null && tab == kTabHome;
      _lastTab = tab;
      if (back) _scheduleReload();
    }
  }

  @override
  void didUpdateWidget(HomeGuideCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.advisor.guideKey != widget.advisor.guideKey) {
      _signature = null;
      _thread = _Thread.unknown;
      _last = null;
      _scheduleReload();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _consultation?.removeListener(_onListChanged);
    _unread?.removeListener(_onUnreadChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleReload();
  }

  /// Nouveau message (notification au premier plan, push ouvert…) : le
  /// compteur serveur bouge -> on relit le fil tout de suite.
  void _onUnreadChanged() {
    final n = _unread?.consultation ?? 0;
    if (n == _lastUnread) {
      if (mounted) setState(() {});
      return;
    }
    _lastUnread = n;
    _scheduleReload();
  }

  /// La liste a changé (aperçu / activité) : relit le dernier message
  /// seulement si le fil du guide a réellement bougé.
  void _onListChanged() {
    final c = _consultation;
    if (c == null || c.consultationsLoading || !mounted) return;
    final thread = _threadOf(c);
    if (thread == null) {
      if (c.consultationsError == null && _thread != _Thread.empty) {
        setState(() {
          _thread = _Thread.empty;
          _last = null;
          _signature = null;
        });
      }
      return;
    }
    if (_sig(thread) != _signature) unawaited(_loadLast(thread));
  }

  ConsultationSummaryDto? _threadOf(ConsultationController c) {
    for (final t in c.consultations) {
      if (t.advisorId == widget.advisor.guideKey) return t;
    }
    return null;
  }

  String _sig(ConsultationSummaryDto t) =>
      '${t.id}|${t.lastActivityAt?.toIso8601String()}|${t.preview}|'
      '${_unread?.consultation ?? 0}';

  void _scheduleReload() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_reload());
    });
  }

  Future<void> _reload() async {
    final c = _consultation;
    if (c == null) return;
    if (_loading) {
      _reloadQueued = true;
      return;
    }
    _loading = true;
    try {
      await c.refreshConsultations();
      if (!mounted) return;
      final thread = _threadOf(c);
      if (thread == null) {
        if (c.consultationsError == null) {
          setState(() {
            _thread = _Thread.empty;
            _last = null;
            _signature = null;
          });
        }
        return;
      }
      // Déjà relu par [_onListChanged] si le fil a bougé : no-op sinon.
      await _loadLast(thread);
    } finally {
      _loading = false;
      if (_reloadQueued && mounted) {
        _reloadQueued = false;
        unawaited(_reload());
      }
    }
  }

  Future<void> _loadLast(ConsultationSummaryDto thread) async {
    final c = _consultation;
    if (c == null) return;
    final sig = _sig(thread);
    if (sig == _signature) return;
    _signature = sig;
    final res = await c.lastMessageOf(thread.id);
    if (!mounted || _signature != sig) return;
    if (!res.ok) {
      // Erreur réseau : on garde l'état connu (et on réessaiera).
      _signature = null;
      if (_thread == _Thread.unknown) {
        setState(() => _thread = _Thread.active);
      }
      return;
    }
    setState(() {
      _last = res.last;
      _thread = res.last == null ? _Thread.empty : _Thread.active;
    });
  }

  Future<void> _open({String? draft}) async {
    await openGuideChat(
      context,
      advisor: widget.advisor,
      initialMessage: draft,
    );
    if (mounted) unawaited(_reload());
  }

  @override
  Widget build(BuildContext context) {
    final unread = UnreadScope.maybeOf(context)?.consultation ?? 0;
    final name = widget.advisor.name;
    final last = _last;
    final fromGuide = last != null && last.role != 'user';
    final hasNew = unread > 0 && _thread != _Thread.empty;

    final String status;
    if (_thread == _Thread.active && fromGuide && last.timestamp != null) {
      status = 'votre échange, ${guideRelativeTime(last.timestamp!)}';
    } else {
      status = 'disponible';
    }

    final String cta;
    switch (_thread) {
      case _Thread.unknown:
        cta = 'Parler avec $name';
      case _Thread.empty:
        cta = 'Commencer ma consultation';
      case _Thread.active:
        cta = (hasNew || fromGuide)
            ? 'Reprendre avec $name'
            : 'Continuer la discussion';
    }

    final radius = BorderRadius.circular(26);
    return Semantics(
      key: const Key('home-guide-hero'),
      container: true,
      label: coachText('Guide personnel $name'),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: hasNew
                ? AuryelColors.goldLight.withValues(alpha: 0.75)
                : AuryelColors.hairlineGold,
          ),
          // Fond opaque : une ombre sous un fond translucide se verrait
          // à travers la carte.
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              Color.alphaBlend(
                AuryelColors.haloViolet.withValues(alpha: 0.38),
                AuryelColors.backgroundMid,
              ),
              AuryelColors.surface,
              AuryelColors.backgroundMid,
            ],
            stops: const [0, 0.55, 1],
          ),
          boxShadow: [
            BoxShadow(
              color: (hasNew ? AuryelColors.gold : Colors.black).withValues(
                alpha: hasNew ? 0.16 : 0.28,
              ),
              blurRadius: hasNew ? 22 : 28,
              offset: hasNew ? Offset.zero : const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('home-guide-card'),
            borderRadius: radius,
            onTap: () => _open(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    label: coachText(widget.guideLabel),
                    name: name,
                    status: status,
                    live: _thread == _Thread.active && fromGuide,
                    unread: hasNew ? unread : 0,
                    portraitAsset: widget.portraitAsset,
                  ),
                  const SizedBox(height: 10),
                  if (_thread == _Thread.active && last != null)
                    _LastMessageBubble(message: last, highlight: hasNew)
                  else if (_thread == _Thread.empty)
                    _Waiting(name: name),
                  const SizedBox(height: 12),
                  AuryelGoldButton(
                    key: const Key('home-guide-consultation-cta'),
                    label: cta,
                    height: 46,
                    onTap: () => _open(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.label,
    required this.name,
    required this.status,
    required this.live,
    required this.unread,
    required this.portraitAsset,
  });

  final String label;
  final String name;
  final String status;
  final bool live;
  final int unread;
  final String portraitAsset;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final arch = (width * 0.2).clamp(64.0, 80.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AuryelText.overline(color: AuryelColors.textMuted)
                    .copyWith(fontSize: 9.5, letterSpacing: 2.8),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  name,
                  maxLines: 1,
                  style: AuryelText.guideName(fontSize: 36),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                key: const Key('home-guide-status'),
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: live ? AuryelColors.goldLight : AuryelColors.gold,
                      boxShadow: [
                        BoxShadow(
                          color: AuryelColors.goldLight.withValues(
                            alpha: live ? 0.7 : 0.35,
                          ),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.body(
                        fontSize: 13,
                        fontWeight: live ? FontWeight.w600 : FontWeight.w500,
                        color: live
                            ? AuryelColors.goldLight
                            : AuryelColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              if (unread > 0) ...[
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: _UnreadBadge(count: unread),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        GuideArch(portraitAsset: portraitAsset, maxWidth: arch),
      ],
    );
  }
}

class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count == 1 ? '1 nouveau message' : '$count nouveaux messages';
    return Container(
      key: const Key('home-guide-unread-badge'),
      padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
      decoration: BoxDecoration(
        gradient: AuryelColors.goldMetalGradient,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.gold.withValues(alpha: 0.35),
            blurRadius: 12,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const PhosphorIcon(
            PhosphorIconsFill.chatCircleDots,
            size: 13,
            color: AuryelColors.backgroundDeep,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: AuryelText.body(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AuryelColors.backgroundDeep,
            ),
          ),
        ],
      ),
    );
  }
}

/// Aperçu du dernier message, dessiné comme une bulle de la discussion.
class _LastMessageBubble extends StatelessWidget {
  const _LastMessageBubble({required this.message, required this.highlight});

  final ConsultationMessageDto message;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final mine = message.role == 'user';
    final text = message.content.replaceAll(RegExp(r'\s+'), ' ').trim();
    final style = AuryelText.body(
      fontSize: 14,
      height: 1.38,
      color: mine ? AuryelColors.textMuted : AuryelColors.textCream,
    );
    return Container(
      key: const Key('home-guide-last-message'),
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 8),
      decoration: BoxDecoration(
        color: highlight
            ? AuryelColors.gold.withValues(alpha: 0.10)
            : AuryelColors.backgroundDeep.withValues(alpha: 0.42),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(6),
          topRight: Radius.circular(18),
          bottomLeft: Radius.circular(18),
          bottomRight: Radius.circular(18),
        ),
        border: Border.all(
          color: highlight
              ? AuryelColors.goldLight.withValues(alpha: 0.35)
              : AuryelColors.glassBorder,
        ),
      ),
      child: RichText(
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: style,
          children: [
            if (mine)
              TextSpan(
                text: 'Toi : ',
                style: style.copyWith(fontWeight: FontWeight.w600),
              ),
            TextSpan(text: text),
          ],
        ),
      ),
    );
  }
}

/// Aucune discussion : « … t'attend ». Les thèmes (Amour, Mon ex…) sont
/// juste sous la carte, sur l'accueil (01/11/2026).
class _Waiting extends StatelessWidget {
  const _Waiting({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('home-guide-waiting'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '$name t’attend',
        style: AuryelText.quote(fontSize: 21, color: AuryelColors.textCream),
      ),
      const SizedBox(height: 2),
      Text(
        'Choisis un sujet juste en dessous, ou écris-lui librement.',
        style: AuryelText.body(fontSize: 12.5, color: AuryelColors.textMuted),
      ),
      // Offre de bienvenue (compte gratuit, jamais en détresse).
      if (hasWelcomeTime(ConsultationScope.maybeOf(context))) ...[
        const SizedBox(height: 6),
        Row(
          key: const Key('home-guide-welcome'),
          children: [
            const PhosphorIcon(
              PhosphorIconsFill.gift,
              size: 14,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Tes 3 premières réponses sont offertes.',
                style: AuryelText.body(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
      ],
    ],
  );
}

/// Ligne discrète sous la carte du guide : temps disponible (serveur) et
/// série de jours. Lien Premium seulement pour un compte gratuit CONNU au
/// temps bas, jamais en détresse.
class HomeGuideMetaLine extends StatelessWidget {
  const HomeGuideMetaLine({super.key, required this.consultation});

  final ConsultationController? consultation;

  static String timeLabel(ConsultationController? c) {
    if (c == null) return 'Chargement du temps disponible';
    final t = c.time;
    final quota = c.quota;
    if (t == null) {
      if (quota?.firstFreeAvailable == true) return '3 réponses offertes';
      if (quota == null) return 'Chargement du temps disponible';
      return ConsultationController.kAucuneReponse;
    }
    // Étape 5 (11/11/2026) : réponses du guide d'abord.
    if (t.repliesTotal > 0) {
      final n = ConsultationController.formatReplies(t.repliesTotal);
      if (t.repliesFree > 0 && t.repliesPremium + t.repliesPurchased == 0) {
        return t.repliesFree > 1 ? '$n offertes' : '$n offerte';
      }
      return t.repliesTotal > 1 ? '$n restantes' : '$n restante';
    }
    final premium = t.premiumRemainingSeconds;
    if (quota?.isPremium == true && premium > 0) {
      return '${ConsultationController.formatEnReponses(premium)} Premium restantes';
    }
    final firstFree = t.firstFreeRemainingSeconds;
    if (firstFree > 0 && quota?.isPremium != true) {
      return '${ConsultationController.formatEnReponses(firstFree)} offertes restantes';
    }
    if (t.totalRemainingSeconds > 0) {
      return '${ConsultationController.formatEnReponses(t.totalRemainingSeconds)} disponibles';
    }
    if (quota?.firstFreeAvailable == true) return '3 réponses offertes';
    return ConsultationController.kAucuneReponse;
  }

  /// Compte gratuit CONNU (jamais sur un statut inconnu), temps bas ou
  /// épuisé, plus de temps offert à ouvrir, et jamais en détresse.
  static bool suggestPremium(ConsultationController? c) {
    final quota = c?.quota;
    if (quota == null || quota.isPremium || quota.distress) return false;
    if (quota.firstFreeAvailable) return false;
    final total = c?.time?.totalRemainingSeconds ?? 0;
    final reponses = c?.time?.repliesTotal ?? 0;
    return total <= 5 * 60 && reponses <= 1;
  }

  @override
  Widget build(BuildContext context) {
    final c = consultation;
    final muted = AuryelText.body(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AuryelColors.textMuted,
    );
    return Wrap(
      key: const Key('home-time-card'),
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PhosphorIcon(
              PhosphorIconsLight.hourglass,
              size: 13,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                timeLabel(c),
                key: const Key('home-consultation-time-value'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ],
        ),
        ValueListenableBuilder<StreakView>(
          valueListenable: StreakSync.instance.view,
          builder: (context, streak, _) {
            if (streak.current <= 0) return const SizedBox.shrink();
            final lit = streak.activeToday;
            return Row(
              key: const Key('home-streak'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('·', style: muted),
                const SizedBox(width: 6),
                PhosphorIcon(
                  lit ? PhosphorIconsFill.flame : PhosphorIconsRegular.flame,
                  size: 13,
                  color: lit ? AuryelColors.goldLight : AuryelColors.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  '${streak.current} jour${streak.current > 1 ? 's' : ''}',
                  style: muted,
                ),
              ],
            );
          },
        ),
        if (suggestPremium(c))
          GestureDetector(
            key: const Key('home-time-premium-link'),
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PremiumScreen()),
            ),
            child: Text(
              'Continuer avec Premium',
              style:
                  AuryelText.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.goldLight,
                  ).copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: AuryelColors.goldLight,
                  ),
            ),
          ),
      ],
    );
  }
}

/// Accueil (11/11/2026, maquette écran 6) : UNE carte, UN bouton principal.
/// « Retrouve Luna · Ta consultation est prête à reprendre » +
/// « Reprendre ma consultation » ; sans consultation : « Parle à Luna ».
class HomeRetrouveGuide extends StatelessWidget {
  const HomeRetrouveGuide({
    super.key,
    required this.advisor,
    required this.portraitAsset,
  });

  final AdvisorInfo advisor;
  final String portraitAsset;

  @override
  Widget build(BuildContext context) {
    final consultation = ConsultationScope.maybeOf(context);
    final unread = UnreadScope.maybeOf(context)?.consultation ?? 0;
    final active = consultation?.hasResumableConsultation ?? false;
    // 11/11/2026 : plus aucune réponse (ni temps) -> on ne dit plus « prête à
    // reprendre » ; le bouton ouvre la conversation (12/11). Jamais en détresse, et
    // seulement une fois le solde réellement chargé.
    final epuise =
        active &&
        consultation?.time != null &&
        !(consultation?.hasActiveSession ?? true) &&
        !(consultation?.distress ?? false);
    final name = advisor.name;
    final titre = active ? 'Retrouve $name' : 'Parle à $name';
    final sousTitre = unread > 0
        ? '$name t’a répondu.'
        : epuise
        // Audit B17 (02/12/2026) : plus de « consultation terminée » ; on dit
        // ce qui est épuisé (jamais une « consultation » pour un abonné).
        ? ((consultation?.quota?.isPremium ?? false)
              ? 'Tes réponses du mois sont utilisées. $name garde le fil de '
                    'ton histoire.'
              : 'Tu n’as plus de réponses pour l’instant. $name garde le fil '
                    'de ton histoire.')
        : active
        ? 'Ta consultation est prête à reprendre.'
        : 'Pose ta question, $name garde le fil.';
    final bouton = epuise
        ? 'Continuer avec $name'
        : active
        ? 'Reprendre ma consultation'
        : 'Commencer ma consultation';
    final radius = BorderRadius.circular(24);
    return Container(
      key: const Key('home-guide-hero'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: unread > 0
              ? AuryelColors.goldLight.withValues(alpha: 0.75)
              : AuryelColors.hairlineGold,
        ),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color.alphaBlend(
              AuryelColors.haloViolet.withValues(alpha: 0.38),
              AuryelColors.backgroundMid,
            ),
            AuryelColors.surface,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AuryelColors.gold, width: 1.5),
                  image: DecorationImage(
                    image: AssetImage(portraitAsset),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titre, style: AuryelText.displaySerif(fontSize: 28)),
                    const SizedBox(height: 2),
                    Text(
                      sousTitre,
                      key: const Key('home-retrouve-sous-titre'),
                      style: AuryelText.body(
                        fontSize: 15,
                        height: 1.35,
                        color: AuryelColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AuryelGoldButton(
            key: const Key('home-guide-consultation-cta'),
            label: bouton,
            height: 50,
            // 12/11/2026 : même épuisée, la consultation s'ouvre dans la
            // conversation : la question gardée et « Continuer avec … » y
            // attendent (achat sans quitter le fil).
            onTap: () => openGuideChat(context, advisor: advisor),
          ),
        ],
      ),
    );
  }
}
