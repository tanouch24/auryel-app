import 'package:flutter/material.dart';

import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/onboarding_scaffold.dart';

/// Point de passage réservé au lot d'attribution du guide.
/// Aucun guide n'est choisi et l'onboarding n'est pas clôturé dans ce lot.
class GuideAssignmentEntryScreen extends StatelessWidget {
  const GuideAssignmentEntryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final signals = AuryelStateScope.of(context).profileSignals;
    return OnboardingScaffold(
      step: 4,
      totalSteps: 4,
      title: 'La rencontre commence ici.',
      subtitle: signals.cautiousSummary,
      ctaLabel: 'Découvrir mon guide',
      onCta: () => ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La rencontre avec ton guide arrive dans la prochaine étape.',
          ),
        ),
      ),
      child: Text('Ton espace est prêt.', style: AuryelText.bodyText()),
    );
  }
}
