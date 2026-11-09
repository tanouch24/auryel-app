import '../../analytics/journey.dart';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../analytics/first_party_analytics.dart';
import '../../config/legal_texts.dart';
import '../../data/ai_consent_store.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/ai_transparency_note.dart';
import '../../widgets/quiz_widgets.dart';
import '../ai_consent_screen.dart';
import '../legal_document_screen.dart';

/// Quiz de découverte, dernière étape (22/10/2026) : accord IA ET 18 ans en
/// un seul bouton (09/11/2026, avant : deux cases) sur
/// UN écran. Même fond juridique que [AiConsentScreen] ([AiConsentDetails],
/// phrase IA canonique [kAiTransparencyText], politique de confidentialité),
/// sans case à cocher. La date de naissance a déjà été
/// vérifiée (≥ 18 ans) ; [AdultGate] et le serveur restent les garde-fous.
class QuizConsentScreen extends StatefulWidget {
  const QuizConsentScreen({
    super.key,
    required this.onAccepted,
    this.progress,
    this.onBack,
  });

  final VoidCallback onAccepted;
  final double? progress;
  final VoidCallback? onBack;

  @override
  State<QuizConsentScreen> createState() => _QuizConsentScreenState();
}

class _QuizConsentScreenState extends State<QuizConsentScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('accord_quiz', 20);
  }

  bool _saving = false;

  bool get _ready => !_saving;

  Future<void> _accept() async {
    if (!_ready) return;
    setState(() => _saving = true);
    await AiConsentStore.recordConsent();
    if (!mounted) return;
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log('ai_consent_accepted');
    setState(() => _saving = false);
    widget.onAccepted();
  }

  void _openPrivacy() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => const LegalDocumentScreen(
        title: 'Politique de confidentialité',
        body: kPrivacyPolicyInAppText,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onBack?.call();
      },
      child: QuizShell(
        key: const Key('quiz-consent-screen'),
        progress: widget.progress,
        onBack: widget.onBack ?? () => Navigator.of(context).maybePop(),
        child: QuizPage(
          overline: 'AVANT DE COMMENCER',
          title: 'Un dernier mot, et ton guide t’attend',
          // Filet : le texte défilant au-dessus ne se colle plus à la phrase.
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(height: 1, color: AuryelColors.hairlineGold),
              const SizedBox(height: 12),
              Text(
                'En continuant, tu confirmes avoir 18 ans ou plus et tu '
                'acceptes que tes informations soient transmises à ces '
                'prestataires d’IA pour obtenir les réponses de ton guide.',
                key: const Key('quiz-consent-terms'),
                textAlign: TextAlign.center,
                style: AuryelText.bodySecondary(),
              ),
            ],
          ),
          ctaKey: const Key('quiz-consent-accept'),
          ctaLabel: _saving ? 'Un instant…' : 'J’ai 18 ans et j’accepte',
          ctaEnabled: _ready,
          onCta: _accept,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(
                  color: AuryelColors.haloViolet.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AuryelColors.hairlineGold),
                ),
                child: Row(
                  children: [
                    const PhosphorIcon(
                      PhosphorIconsLight.sparkle,
                      size: 20,
                      color: AuryelColors.goldLight,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        kAiTransparencyText,
                        style: AuryelText.body(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.textCream,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Pour te répondre, certaines de tes informations sont '
                'transmises à nos prestataires d’intelligence artificielle. '
                'Nous avons besoin de ton accord.',
                style: AuryelText.bodySecondary(),
              ),
              const SizedBox(height: 20),
              const AiConsentDetails(),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('quiz-consent-privacy'),
                  onPressed: _openPrivacy,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(44, 40),
                  ),
                  child: Text(
                    'Lire la politique de confidentialité',
                    style:
                        AuryelText.body(
                          fontSize: 13,
                          color: AuryelColors.goldLight,
                        ).copyWith(
                          decoration: TextDecoration.underline,
                          decorationColor: AuryelColors.goldLight,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Les réponses peuvent être inexactes et ne remplacent pas '
                'l’avis d’un professionnel.',
                style: AuryelText.body(
                  fontSize: 11.5,
                  height: 1.4,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
