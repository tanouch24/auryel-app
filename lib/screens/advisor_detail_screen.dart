import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../state/auryel_state.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../data/guide_profiles.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/home_guide_card.dart' show openGuideChat;
import '../config/app_mode.dart';

/// Fiche complète d'un conseiller : portrait, « répond tout de suite » et
/// style, vocal, sujets, questions qu'on lui pose souvent (un appui ouvre la
/// discussion avec la question en brouillon), exemple de réponse,
/// présentation. Même identité premium noir/or que le reste de l'appli.
///
/// Bas de page (01/11/2026) :
///   * « Consulter … » (or) : ouvre la discussion avec CE guide, sans changer
///     de guide attitré ;
///   * « En faire mon guide » (lien, autre guide seulement) : change le
///     préféré (synchro backend `guide` seul, aucun crédit, aucune
///     consultation créée).
class AdvisorDetailScreen extends StatefulWidget {
  const AdvisorDetailScreen({
    super.key,
    required this.advisor,
    required this.selectedAdvisorName,
  });

  final AdvisorInfo advisor;

  /// Nom du conseiller préféré au moment de l'ouverture — sert au rendu initial.
  /// L'action lit toujours l'état LIVE via [AuryelStateScope].
  final String? selectedAdvisorName;

  @override
  State<AdvisorDetailScreen> createState() => _AdvisorDetailScreenState();
}

class _AdvisorDetailScreenState extends State<AdvisorDetailScreen> {
  bool _busy = false;

  AdvisorInfo get _advisor => widget.advisor;

  Future<void> _consult({String? draft}) async {
    if (_busy) return;
    await openGuideChat(context, advisor: _advisor, initialMessage: draft);
  }

  Future<void> _makePreferred() async {
    if (_busy) return;
    await _choose(AuryelStateScope.of(context));
  }

  Future<void> _choose(AuryelState state) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final consultation = ConsultationScope.maybeReadOf(context);

    // UX-B §7 — une consultation active avec un AUTRE conseiller n'est pas une
    // erreur : elle continue, seul le préféré (prochaine consultation) change.
    final activeOtherId =
        (consultation != null &&
            consultation.hasActiveSession &&
            consultation.active?.advisorId != null &&
            consultation.active!.advisorId.isNotEmpty &&
            consultation.active!.advisorId != _advisor.guideKey)
        ? consultation.active!.advisorId
        : null;

    if (activeOtherId != null) {
      final activeName =
          advisorByGuideKey(activeOtherId)?.name ?? coachText('ton guide');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AuryelColors.surface,
          title: Text(
            'Ta consultation en cours continue',
            style: AuryelText.cardTitle(),
          ),
          content: Text(
            coachText(
              'Ta consultation avec $activeName reste accessible.\n\n'
              '${_advisor.name} deviendra ton guide pour ta prochaine '
              'consultation.',
            ),
            style: AuryelText.bodySecondary(color: AuryelColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Annuler',
                style: AuryelText.body(color: AuryelColors.textMuted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'Choisir ${_advisor.name}',
                style: AuryelText.body(
                  color: AuryelColors.goldLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _busy = true);
    final outcome = await state.changeAdvisor(_advisor.name, _advisor.guideKey);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (outcome) {
      case AdvisorChangeOutcome.synced:
      case AdvisorChangeOutcome.localOnly:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              coachText('${_advisor.name} est maintenant ton guide.'),
            ),
          ),
        );
        navigator.popUntil((r) => r.isFirst);
      case AdvisorChangeOutcome.unchanged:
        navigator.popUntil((r) => r.isFirst);
      case AdvisorChangeOutcome.networkFailed:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              coachText(
                'Connexion impossible — ton guide n’a pas été changé. '
                'Réessaie.',
              ),
            ),
          ),
        );
      case AdvisorChangeOutcome.unauthorized:
        messenger.showSnackBar(
          const SnackBar(content: Text('Ta session a expiré. Reconnecte-toi.')),
        );
        navigator.popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedName = AuryelStateScope.of(context).selectedAdvisor;
    final isSelected = _advisor.name == selectedName;
    final profile = guideProfileOf(_advisor.guideKey);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: PhosphorIcon(
                              PhosphorIconsThin.arrowLeft,
                              size: 22,
                              color: AuryelColors.textMuted,
                            ),
                            splashRadius: 20,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: 132,
                        height: 132,
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AuryelColors.goldGradient,
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            _advisor.assetPath,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(_advisor.name, style: AuryelText.screenTitle()),
                      const SizedBox(height: 6),
                      Text(
                        _advisor.specialty,
                        textAlign: TextAlign.center,
                        style: AuryelText.overline(color: AuryelColors.gold),
                      ),
                      const SizedBox(height: 10),
                      _Availability(style: profile?.style),
                      const SizedBox(height: 24),
                      if (_advisor.voicePath.isNotEmpty)
                        _VoicePlayer(
                          advisorName: _advisor.name,
                          voicePath: _advisor.voicePath,
                        ),
                      if (profile != null) ...[
                        const SizedBox(height: 26),
                        _SectionLabel('SES SUJETS'),
                        const SizedBox(height: 10),
                        Wrap(
                          key: const Key('advisor-themes'),
                          spacing: 7,
                          runSpacing: 7,
                          children: [
                            for (final t in profile.themes)
                              _ThemePill(label: consultThemeLabel(t)),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _SectionLabel('ON LUI DEMANDE SOUVENT'),
                        const SizedBox(height: 8),
                        for (var i = 0; i < profile.questions.length; i++)
                          _QuestionRow(
                            key: Key('advisor-question-$i'),
                            question: profile.questions[i],
                            onTap: () => _consult(draft: profile.questions[i]),
                          ),
                        const SizedBox(height: 22),
                        _SectionLabel('SA FAÇON DE RÉPONDRE'),
                        const SizedBox(height: 10),
                        _SampleBubble(text: profile.sample),
                      ],
                      const SizedBox(height: 26),
                      _SectionLabel('SA PRÉSENTATION'),
                      const SizedBox(height: 10),
                      Text(
                        _advisor.bio,
                        textAlign: TextAlign.left,
                        style: AuryelText.bodyText(),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(28, 0, 28, isSelected ? 20 : 6),
                child: _GoldCta(
                  key: const Key('advisor-consult-cta'),
                  label: 'Consulter ${_advisor.name}',
                  busy: _busy,
                  onTap: () => _consult(),
                ),
              ),
              if (!isSelected)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextButton(
                    key: const Key('advisor-make-preferred'),
                    onPressed: _busy ? null : _makePreferred,
                    child: Text(
                      coachText('En faire mon guide'),
                      style:
                          AuryelText.body(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AuryelColors.goldLight,
                          ).copyWith(
                            decoration: TextDecoration.underline,
                            decorationColor: AuryelColors.goldLight,
                          ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// « ● Répond tout de suite · directe et posée » sous la spécialité.
class _Availability extends StatelessWidget {
  const _Availability({required this.style});

  final String? style;

  @override
  Widget build(BuildContext context) => Row(
    key: const Key('advisor-availability'),
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AuryelColors.available,
        ),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(
          style == null
              ? 'Répond tout de suite'
              : 'Répond tout de suite · ${style!.toLowerCase()}',
          textAlign: TextAlign.center,
          style: AuryelText.body(
            fontSize: 13,
            color: AuryelColors.textSecondary,
          ),
        ),
      ),
    ],
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Text(
      label,
      style: AuryelText.overline(color: AuryelColors.gold)
          .copyWith(fontSize: 10, letterSpacing: 2.4),
    ),
  );
}

class _ThemePill extends StatelessWidget {
  const _ThemePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: AuryelColors.gold.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Text(
      label,
      style: AuryelText.body(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: AuryelColors.textCream,
      ),
    ),
  );
}

/// Question fréquente : un appui ouvre la discussion, question en brouillon.
class _QuestionRow extends StatelessWidget {
  const _QuestionRow({super.key, required this.question, required this.onTap});

  final String question;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          decoration: BoxDecoration(
            color: AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AuryelColors.glassBorder),
          ),
          child: Row(
            children: [
              const PhosphorIcon(
                PhosphorIconsRegular.chatCircleText,
                size: 16,
                color: AuryelColors.goldLight,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  question,
                  style: AuryelText.body(
                    fontSize: 14,
                    color: AuryelColors.textCream,
                  ),
                ),
              ),
              const PhosphorIcon(
                PhosphorIconsRegular.caretRight,
                size: 14,
                color: AuryelColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Exemple de réponse, dessiné comme une bulle du guide dans la discussion.
class _SampleBubble extends StatelessWidget {
  const _SampleBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('advisor-sample'),
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
    decoration: BoxDecoration(
      color: AuryelColors.backgroundDeep.withValues(alpha: 0.45),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(6),
        topRight: Radius.circular(18),
        bottomLeft: Radius.circular(18),
        bottomRight: Radius.circular(18),
      ),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Text(
      '« $text »',
      style: AuryelText.quote(fontSize: 17, color: AuryelColors.textCream),
    ),
  );
}

class _GoldCta extends StatelessWidget {
  const _GoldCta({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            gradient: AuryelColors.goldGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: busy ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Center(
                child: busy
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(
                            AuryelColors.backgroundDeep,
                          ),
                        ),
                      )
                    : Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AuryelText.button(),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lecteur du vocal de présentation — design sobre, bouton play or.
class _VoicePlayer extends StatefulWidget {
  const _VoicePlayer({required this.advisorName, required this.voicePath});

  final String advisorName;
  final String voicePath;

  @override
  State<_VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<_VoicePlayer> {
  final _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player.onPositionChanged.listen((p) {
      if (mounted) setState(() => _position = p);
    });
    _player.onDurationChanged.listen((d) {
      if (mounted) setState(() => _duration = d);
    });
    _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_isPlaying) {
      await _player.pause();
    } else {
      await _player.play(AssetSource(widget.voicePath));
    }
    if (mounted) setState(() => _isPlaying = !_isPlaying);
  }

  String _format(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(1, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final progress = _duration.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.warmBorder, width: 1),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _toggle,
              child: Ink(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AuryelColors.goldGradient,
                ),
                child: Center(
                  child: PhosphorIcon(
                    _isPlaying
                        ? PhosphorIconsFill.pause
                        : PhosphorIconsFill.play,
                    size: 20,
                    color: AuryelColors.backgroundDeep,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('PRÉSENTATION VOCALE', style: AuryelText.overline()),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: AuryelColors.warmBorder,
                    valueColor: const AlwaysStoppedAnimation(AuryelColors.gold),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_format(_position)} / ${_format(_duration)}',
                  style: AuryelText.body(
                    fontSize: 10.5,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
