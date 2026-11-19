import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/rewards_api.dart';
import '../data/content_repository.dart';
import '../data/daily_thought.dart';
import '../data/streak_sync.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/wellbeing_ebooks_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/action_feedback.dart';
import '../widgets/auryel_banner.dart';
import '../widgets/gold_button.dart';
import '../widgets/lune_dessinee.dart';
import '../widgets/premium_decor.dart';
import 'consultation_screen.dart';
import 'yes_no_screen.dart';
import 'wellbeing_library_screen.dart';
import '../config/app_mode.dart';

/// Bien-être V1 : un contenu éditorial utile aujourd'hui, puis une
/// bibliothèque claire. Le programme historique reste hors du parcours actif.
class WellbeingProgramScreen extends StatefulWidget {
  const WellbeingProgramScreen({super.key});

  @override
  State<WellbeingProgramScreen> createState() => _WellbeingProgramScreenState();
}

class _WellbeingProgramScreenState extends State<WellbeingProgramScreen> {
  DailyThought? _thought;
  SkyToday? _sky;
  Object? _error;
  bool _loading = true;
  ContentRepository? _content;
  DailyThoughtRepository? _embeddedThoughts;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_content != null) return;
    _content = ContentScope.maybeOf(context);
    _embeddedThoughts = _content == null ? DailyThoughtRepository() : null;
    _loadToday();
  }

  Future<void> _loadSky() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null || !auth.isSignedIn) return;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return;
      final sky = await api.getSkyToday(token);
      if (mounted) setState(() => _sky = sky);
    } catch (_) {
      if (mounted) {
        showRetrySnackBar(
          context,
          'Ton ciel du jour n’a pas pu se charger. Réessaie.',
        );
      }
    }
  }

  Future<void> _loadToday() async {
    unawaited(_loadSky());
    unawaited(StreakSync.instance.refresh());
    try {
      final thought = _content != null
          ? await _content!.thoughtFor(DateTime.now())
          : await _embeddedThoughts!.thoughtFor(DateTime.now());
      if (!mounted) return;
      setState(() {
        _thought = thought;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error;
      });
    }
  }

  void _openConsultation() {
    final thought = _thought;
    if (thought == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConsultationScreen(
          showBack: true,
          pendingContext:
              'J’aimerais parler avec toi de la pensée du jour : ${thought.phrase}\n\n${thought.interpretation}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ebooks = WellbeingEbooksScope.maybeOf(context);
    return TickerMode(
      // V1 Bien-être n'a pas d'animation persistante. Le ticker reste
      // désactivé afin qu'un RefreshIndicator monté hors écran ne conserve
      // pas de callback après une navigation/transition.
      enabled: false,
      child: _scaffold(
        RefreshIndicator(
          onRefresh: _loadToday,
          color: AuryelColors.goldLight,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            children: [
              Text(
                'AURYEL · BIEN-ÊTRE',
                style: AuryelText.overline(color: AuryelColors.goldLight)
                    .copyWith(fontSize: 10, letterSpacing: 2.6),
              ),
              const SizedBox(height: 6),
              Text(
                'Aujourd’hui',
                style: AuryelText.displaySerif(fontSize: 36, height: 1.05),
              ),
              const SizedBox(height: 6),
              ValueListenableBuilder<StreakView>(
                valueListenable: StreakSync.instance.view,
                builder: (context, streak, _) => streak.current < 2
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${streak.current} jours de suite avec Auryel',
                          key: const Key('wellbeing-streak'),
                          style: AuryelText.body(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ),
              ),
              Text(
                'Une pensée pour ta journée, et de quoi prendre soin de toi.',
                style: AuryelText.body(
                  fontSize: 14,
                  height: 1.4,
                  color: AuryelColors.textMuted,
                ),
              ),
              const SizedBox(height: 22),
              if (_loading)
                const SizedBox(
                  height: 230,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AuryelColors.goldLight,
                    ),
                  ),
                )
              else if (_error != null || _thought == null)
                _errorState()
              else ...[
                _todayCard(_thought!),
                const SizedBox(height: 16),
                AuryelGoldButton(
                  key: const Key('wellbeing-talk-guide'),
                  label: coachText('En parler à mon guide'),
                  onTap: _openConsultation,
                ),
              ],
              if (tirageVisible('horoscope') &&
                  _sky != null &&
                  (_sky!.horoscope != null || _sky!.moonLabel != null)) ...[
                const SizedBox(height: 22),
                _skyCard(_sky!),
              ],
              if (tirageVisible('oui_non')) ...[
                const SizedBox(height: 22),
                _yesNoEntry(),
              ],
              const SizedBox(height: 28),
              _libraryEntry(ebooks),
            ],
          ),
        ),
      ),
    );
  }

  static BoxDecoration get _glass => BoxDecoration(
    color: AuryelColors.glassSurface,
    borderRadius: BorderRadius.circular(22),
    border: Border.all(color: AuryelColors.glassBorder),
  );

  Widget _todayCard(DailyThought thought) => Container(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
    decoration: _glass.copyWith(
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RÉFLEXION DU JOUR',
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.2),
        ),
        const SizedBox(height: 14),
        Text(
          thought.phrase,
          style: AuryelText.displaySerif(
            fontSize: 26,
            height: 1.18,
            color: AuryelColors.textCream,
          ),
        ),
        const SizedBox(height: 16),
        const StarOrnament(),
        const SizedBox(height: 16),
        Text(
          thought.interpretation,
          style: AuryelText.body(
            fontSize: 14.5,
            height: 1.55,
            color: AuryelColors.textSecondary,
          ),
        ),
      ],
    ),
  );

  Widget _yesNoEntry() => Material(
    color: Colors.transparent,
    child: InkWell(
      key: const Key('wellbeing-yesno'),
      borderRadius: BorderRadius.circular(22),
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const YesNoScreen())),
      child: Ink(
        decoration: _glass,
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: Row(
          children: [
            const PhosphorIcon(
              PhosphorIconsLight.cards,
              size: 28,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tirage Oui / Non',
                    style: AuryelText.displaySerif(fontSize: 22),
                  ),
                  Text(
                    'Gratuit et illimité',
                    style: AuryelText.body(
                      fontSize: 12.5,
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

  Widget _skyCard(SkyToday sky) {
    final moon = sky.moonLabel;
    return Container(
      key: const Key('wellbeing-sky'),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: _glass,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sky.sign == null
                ? 'TON CIEL DU JOUR'
                : 'TON CIEL DU JOUR · ${sky.sign!.toUpperCase()}',
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10, letterSpacing: 2.2),
          ),
          if (sky.horoscope != null) ...[
            const SizedBox(height: 12),
            Text(
              sky.horoscope!,
              style: AuryelText.body(
                fontSize: 14.5,
                height: 1.55,
                color: AuryelColors.textSecondary,
              ),
            ),
          ],
          if (moon != null) ...[
            const SizedBox(height: 14),
            const StarOrnament(),
            const SizedBox(height: 12),
            Row(
              children: [
                LuneDessinee(
                  fraction: sky.moonFractionAffichee ?? 0,
                  taille: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    moon,
                    style: AuryelText.body(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.textCream,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _libraryEntry(WellbeingEbooksController? ebooks) {
    final count = ebooks?.ebooks.length ?? 0;
    final radius = BorderRadius.circular(22);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: radius,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WellbeingLibraryScreen(ebooksController: ebooks),
          ),
        ),
        child: Ink(
          decoration: _glass,
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AuryelColors.hairlineGold),
                ),
                child: const Center(
                  child: PhosphorIcon(
                    PhosphorIconsLight.bookOpen,
                    color: AuryelColors.goldLight,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bibliothèque',
                      style: AuryelText.displaySerif(fontSize: 22),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      count == 0
                          ? coachText('Méditations et guides à découvrir')
                          : coachText(
                              '$count guide${count > 1 ? 's' : ''} · méditations disponibles',
                            ),
                      style: AuryelText.body(
                        fontSize: 12.5,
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

  Widget _errorState() => Container(
    padding: const EdgeInsets.all(20),
    decoration: _glass,
    child: Column(
      children: [
        Text(
          'Le contenu du jour est momentanément indisponible.',
          textAlign: TextAlign.center,
          style: AuryelText.body(color: AuryelColors.textSecondary),
        ),
        TextButton(onPressed: _loadToday, child: const Text('Réessayer')),
      ],
    ),
  );

  Widget _scaffold(Widget body) {
    final consultation = ConsultationScope.maybeReadOf(context);
    final banner = consultation == null
        ? const SizedBox.shrink()
        : ListenableBuilder(
            listenable: consultation,
            builder: (context, _) =>
                AuryelBanner(isPremium: consultation.quota?.isPremium),
          );
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: Column(
              children: [
                Expanded(child: body),
                banner,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
