import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../analytics/first_party_analytics.dart';
import '../data/exercise.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart';

class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({super.key, required this.exercise});
  final Exercise exercise;

  @override
  Widget build(BuildContext context) => PremiumPageScaffold(
    title: 'Exercice',
    body: ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        if (exercise.imageUrl != null) ...[
          _ExerciseImage(url: exercise.imageUrl!),
          const SizedBox(height: 22),
        ],
        PremiumPageHeading(
          eyebrow: exercise.categoryLabel,
          title: exercise.title,
        ),
        const SizedBox(height: 12),
        Text(exercise.description, style: AuryelText.bodyText()),
        const SizedBox(height: 14),
        _MetaLine(text: '${exercise.durationLabel}  ·  ${exercise.level}'),
        if (exercise.precautions.trim().isNotEmpty) ...[
          const SizedBox(height: 20),
          PremiumGlassCard(
            margin: EdgeInsets.zero,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PhosphorIcon(
                  PhosphorIconsLight.info,
                  size: 20,
                  color: AuryelColors.goldLight,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('À garder en tête', style: AuryelText.cardTitle()),
                      const SizedBox(height: 6),
                      Text(exercise.precautions, style: AuryelText.bodyText()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 26),
        const StarOrnament(),
        const SizedBox(height: 18),
        Text('Déroulé', style: AuryelText.displaySerif(fontSize: 24)),
        const SizedBox(height: 10),
        for (final step in exercise.steps) _StepRow(step: step),
        const SizedBox(height: 22),
        AuryelGoldButton(
          label: 'Commencer',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ExerciseSessionScreen(exercise: exercise),
            ),
          ),
        ),
      ],
    ),
  );
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const PhosphorIcon(
        PhosphorIconsLight.timer,
        size: 16,
        color: AuryelColors.textMuted,
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: AuryelText.bodySecondary())),
    ],
  );
}

/// Étape numérotée : pastille or, titre, consigne, durée éventuelle.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});
  final ExerciseStep step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AuryelColors.glassSurface,
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Text(
            '${step.order}',
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AuryelColors.goldLight,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(step.title, style: AuryelText.cardTitle()),
              const SizedBox(height: 4),
              Text(step.instruction, style: AuryelText.bodySecondary()),
            ],
          ),
        ),
        if (step.seconds != null) ...[
          const SizedBox(width: 10),
          Text('${step.seconds}s', style: AuryelText.bodySecondary()),
        ],
      ],
    ),
  );
}

class _ExerciseImage extends StatelessWidget {
  const _ExerciseImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => AspectRatio(
    // Les illustrations montrent des postures : un cadre plus haut évite de
    // couper la tête, les mains ou les jambes comme le faisait le 16:10.
    aspectRatio: 4 / 5,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: ColoredBox(
          color: AuryelColors.surfaceLight,
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : const _ExerciseImageFallback(),
            errorBuilder: (context, error, stackTrace) =>
                const _ExerciseImageFallback(),
          ),
        ),
      ),
    ),
  );
}

class _ExerciseImageFallback extends StatelessWidget {
  const _ExerciseImageFallback();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AuryelColors.surfaceLight,
    child: Center(
      child: PhosphorIcon(
        PhosphorIconsLight.flowerLotus,
        color: AuryelColors.goldLight,
        size: 38,
      ),
    ),
  );
}

class ExerciseSessionScreen extends StatelessWidget {
  const ExerciseSessionScreen({super.key, required this.exercise});
  final Exercise exercise;

  @override
  Widget build(BuildContext context) => PremiumPageScaffold(
    title: exercise.title,
    body: ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      children: [
        const PremiumPageHeading(
          eyebrow: 'Séance',
          title: 'Prends ton temps.',
          subtitle:
              'Suis les étapes à ton rythme, sans chercher la performance.',
        ),
        const SizedBox(height: 24),
        for (final step in exercise.steps)
          PremiumGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.title, style: AuryelText.cardTitle()),
                const SizedBox(height: 6),
                Text(step.instruction, style: AuryelText.bodyText()),
              ],
            ),
          ),
        const SizedBox(height: 20),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Terminer'),
        ),
      ],
    ),
  );
}

class ExerciseDailySessionScreen extends StatefulWidget {
  const ExerciseDailySessionScreen({super.key, required this.exercises});
  final List<Exercise> exercises;

  @override
  State<ExerciseDailySessionScreen> createState() =>
      _ExerciseDailySessionScreenState();
}

class _ExerciseDailySessionScreenState
    extends State<ExerciseDailySessionScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercises[_index];
    final last = _index == widget.exercises.length - 1;
    return PremiumPageScaffold(
      title: 'Exercice ${_index + 1}/5',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          if (exercise.imageUrl != null)
            _ExerciseImage(url: exercise.imageUrl!),
          const SizedBox(height: 20),
          PremiumPageHeading(
            eyebrow: exercise.categoryLabel,
            title: exercise.title,
          ),
          const SizedBox(height: 10),
          Text(exercise.description, style: AuryelText.bodyText()),
          const SizedBox(height: 16),
          for (final step in exercise.steps) _StepRow(step: step),
          const SizedBox(height: 22),
          AuryelGoldButton(
            key: Key(last ? 'daily-exercise-finish' : 'daily-exercise-next'),
            label: last ? 'Séance terminée' : 'Exercice suivant',
            onTap: () {
              if (last) {
                unawaited(
                  FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
                    'content_completed',
                    properties: {
                      'content_type': 'exercise',
                      'content_id': exercise.id,
                    },
                  ),
                );
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => const _DailyExerciseCompleteScreen(),
                  ),
                );
              } else {
                setState(() => _index++);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _DailyExerciseCompleteScreen extends StatelessWidget {
  const _DailyExerciseCompleteScreen();

  @override
  Widget build(BuildContext context) => PremiumPageScaffold(
    title: 'Séance terminée',
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const PhosphorIcon(
              PhosphorIconsLight.checkCircle,
              size: 64,
              color: AuryelColors.goldLight,
            ),
            const SizedBox(height: 18),
            Text(
              'Tu as pris ce moment pour toi.',
              style: AuryelText.displaySerif(fontSize: 28),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 26),
            AuryelGoldButton(
              label: 'Retour au Bien-être',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    ),
  );
}
