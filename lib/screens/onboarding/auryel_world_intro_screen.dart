import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/onboarding_scaffold.dart';
import 'guide_assignment_entry_screen.dart';

class AuryelWorldIntroScreen extends StatefulWidget {
  const AuryelWorldIntroScreen({super.key});

  @override
  State<AuryelWorldIntroScreen> createState() => _AuryelWorldIntroScreenState();
}

class _AuryelWorldIntroScreenState extends State<AuryelWorldIntroScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
      analytics?.log('world_intro_viewed');
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstName = AuryelStateScope.of(context).firstName;
    return OnboardingScaffold(
      step: 4,
      totalSteps: 4,
      title: firstName == null
          ? 'Bienvenue dans Auryel.'
          : 'Bienvenue, $firstName.',
      subtitle: 'Un guide personnel va apprendre à te connaître et garder le fil de ton histoire.',
      ctaLabel: 'Découvrir mon guide',
      onCta: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const GuideAssignmentEntryScreen()),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 30, bottom: 70),
        child: Text(
          'Ici, chaque échange compte.',
          style: AuryelText.display(
            fontSize: 22,
            fontWeight: FontWeight.w500,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}
