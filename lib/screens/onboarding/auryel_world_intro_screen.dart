import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/ai_consent_store.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/onboarding_scaffold.dart';
import '../ai_consent_screen.dart';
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
      onBack: () async {
        await AuryelStateScope.of(context).setOnboardingStep('profile');
        if (context.mounted) Navigator.of(context).pop();
      },
      title: firstName == null
          ? 'Bienvenue dans Auryel.'
          : 'Bienvenue, $firstName.',
      subtitle: 'Un guide personnel va apprendre à te connaître et garder le fil de ton histoire.',
      ctaLabel: 'Entrer dans Auryel',
      onCta: () async {
        final state = AuryelStateScope.of(context);
        await state.setOnboardingStep('assignment');
        if (!context.mounted) return;
        // Accord IA (Apple 5.1.2(i)) AVANT la révélation du guide et toute
        // première consultation : rien n'a encore été envoyé à l'IA ici.
        final consented = await AiConsentStore.hasConsented();
        if (!context.mounted) return;
        final navigator = Navigator.of(context);
        if (consented) {
          navigator.push(
            MaterialPageRoute(
              builder: (_) => const GuideAssignmentEntryScreen(),
            ),
          );
          return;
        }
        navigator.push(
          MaterialPageRoute(
            builder: (_) => AiConsentScreen(
              onAccepted: () => navigator.pushReplacement(
                MaterialPageRoute(
                  builder: (_) => const GuideAssignmentEntryScreen(),
                ),
              ),
            ),
          ),
        );
      },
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
