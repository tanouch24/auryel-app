import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/auryel_profile_signals.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/explorer_screen_controls.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'auryel_world_intro_screen.dart';

class AuryelProfileScreen extends StatefulWidget {
  const AuryelProfileScreen({super.key});

  @override
  State<AuryelProfileScreen> createState() => _AuryelProfileScreenState();
}

class _AuryelProfileScreenState extends State<AuryelProfileScreen> {
  String? _need;
  String? _tone;
  final _person = TextEditingController();
  bool _personLoaded = false;

  @override
  void dispose() {
    _person.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final saved = AuryelStateScope.of(context).profileSignals;
    _need ??= saved.primaryNeed;
    _tone ??= saved.tonePreference;
    if (!_personLoaded) {
      _personLoaded = true;
      _person.text = saved.personInMind ?? '';
    }
  }

  Future<void> _continue() async {
    if (_need == null || _tone == null) return;
    final state = AuryelStateScope.of(context);
    await state.setProfileSignals(
      AuryelProfileSignals(
        primaryNeed: _need,
        tonePreference: _tone,
        personInMind: _person.text.trim().isEmpty ? null : _person.text.trim(),
      ),
    );
    await state.setOnboardingStep('world_intro');
    if (!mounted) return;
    unawaitedAnalytics(context, 'profile_completed');
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const AuryelWorldIntroScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      step: 3,
      totalSteps: 4,
      onBack: () async {
        await AuryelStateScope.of(context).setOnboardingStep('birth_date');
        if (context.mounted) Navigator.of(context).pop();
      },
      title: 'Qu’est-ce qui t’amène aujourd’hui ?',
      subtitle:
          'Deux repères, simplement. Tu pourras toujours les faire évoluer.',
      ctaLabel: 'Continuer',
      ctaEnabled: _need != null && _tone != null,
      onCta: _continue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('En ce moment, tu veux surtout…', style: AuryelText.cardTitle()),
          const SizedBox(height: 12),
          _ChoiceGroup(
            selected: _need,
            onSelected: (value) => setState(() => _need = value),
            choices: const {
              'comprendre': 'Comprendre',
              'decider': 'Décider',
              'avancer': 'Avancer',
              'etre_ecoute': 'Être écouté',
            },
          ),
          const SizedBox(height: 30),
          Text('Quel ton te ferait du bien ?', style: AuryelText.cardTitle()),
          const SizedBox(height: 12),
          _ChoiceGroup(
            selected: _tone,
            onSelected: (value) => setState(() => _tone = value),
            choices: const {
              'douceur': 'Douceur',
              'franchise': 'Franchise',
              'equilibre': 'Un équilibre des deux',
            },
          ),
          const SizedBox(height: 30),
          Text(
            'Une personne occupe tes pensées en ce moment ?',
            style: AuryelText.cardTitle(),
          ),
          const SizedBox(height: 4),
          Text(
            'Facultatif. Ton guide saura de qui tu parles.',
            style: AuryelText.bodySecondary(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('profile-person-in-mind'),
            controller: _person,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
            decoration: explorerInputDecoration(
              label: 'Son prénom',
              hint: 'Ex. Thomas',
            ),
          ),
        ],
      ),
    );
  }
}

void unawaitedAnalytics(BuildContext context, String event) {
  final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
  if (analytics != null) {
    analytics.log(event);
  }
}

class _ChoiceGroup extends StatelessWidget {
  const _ChoiceGroup({
    required this.selected,
    required this.onSelected,
    required this.choices,
  });

  final String? selected;
  final ValueChanged<String> onSelected;
  final Map<String, String> choices;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: choices.entries.map((entry) {
      final active = selected == entry.key;
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Material(
          color: active
              ? AuryelColors.gold.withValues(alpha: 0.13)
              : AuryelColors.surface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelected(entry.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: active ? AuryelColors.gold : AuryelColors.warmBorder,
                ),
              ),
              child: Text(entry.value, style: AuryelText.body(fontSize: 14.5)),
            ),
          ),
        ),
      );
    }).toList(),
  );
}
