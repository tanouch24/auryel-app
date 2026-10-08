import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/auryel_profile_signals.dart';
import '../../state/auryel_state.dart';
import '../../widgets/explorer_screen_controls.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'auryel_world_intro_screen.dart';

class AuryelProfileScreen extends StatefulWidget {
  const AuryelProfileScreen({super.key});

  @override
  State<AuryelProfileScreen> createState() => _AuryelProfileScreenState();
}

/// Étape facultative : « Une personne occupe tes pensées ? ». Les anciens
/// choix « besoin » et « ton » ont été retirés (08/10/2026) : le guide est
/// attribué à partir du prénom et de la date de naissance, et c'est lui qui
/// présente ce qu'il perçoit de la personne au premier échange.
class _AuryelProfileScreenState extends State<AuryelProfileScreen> {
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
    if (!_personLoaded) {
      _personLoaded = true;
      _person.text = saved.personInMind ?? '';
    }
  }

  Future<void> _continue() async {
    final state = AuryelStateScope.of(context);
    await state.setProfileSignals(
      AuryelProfileSignals(
        primaryNeed: state.profileSignals.primaryNeed,
        tonePreference: state.profileSignals.tonePreference,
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
      title: 'Une personne occupe tes pensées ?',
      subtitle:
          'Facultatif. Ton guide saura de qui tu parles. Pour le reste, '
          'ton prénom et ta date de naissance lui suffisent.',
      ctaLabel: 'Continuer',
      ctaEnabled: true,
      onCta: _continue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
