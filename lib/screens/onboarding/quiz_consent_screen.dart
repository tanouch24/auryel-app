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

/// Quiz de découverte, dernière étape (22/10/2026) : accord IA ET 18 ans sur
/// UN écran. Même fond juridique que [AiConsentScreen] ([AiConsentDetails],
/// phrase IA canonique [kAiTransparencyText], politique de confidentialité),
/// avec deux cases à cocher obligatoires. La date de naissance a déjà été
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

  bool _adult = false;
  bool _ai = false;
  bool _saving = false;

  bool get _ready => _adult && _ai && !_saving;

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
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ConsentCheck(
                key: const Key('quiz-consent-adult'),
                value: _adult,
                onChanged: (v) => setState(() => _adult = v),
                text: 'J’ai 18 ans ou plus.',
              ),
              const SizedBox(height: 8),
              _ConsentCheck(
                key: const Key('quiz-consent-ai'),
                value: _ai,
                onChanged: (v) => setState(() => _ai = v),
                text:
                    'J’accepte que mes informations soient transmises à ces '
                    'prestataires d’IA pour obtenir les réponses de mon guide.',
              ),
            ],
          ),
          ctaKey: const Key('quiz-consent-accept'),
          ctaLabel: _saving ? 'Un instant…' : 'J’accepte et je continue',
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

class _ConsentCheck extends StatelessWidget {
  const _ConsentCheck({
    super.key,
    required this.value,
    required this.onChanged,
    required this.text,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String text;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Semantics(
      checked: value,
      label: text,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            decoration: BoxDecoration(
              color: value
                  ? AuryelColors.gold.withValues(alpha: 0.10)
                  : AuryelColors.glassSurface,
              borderRadius: radius,
              border: Border.all(
                color: value
                    ? AuryelColors.goldLight
                    : AuryelColors.glassBorder,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(top: 1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: value ? AuryelColors.goldLight : Colors.transparent,
                    border: Border.all(
                      color: value
                          ? AuryelColors.goldLight
                          : AuryelColors.textMuted,
                      width: 1.4,
                    ),
                  ),
                  child: value
                      ? const Center(
                          child: PhosphorIcon(
                            PhosphorIconsBold.check,
                            size: 13,
                            color: AuryelColors.backgroundDeep,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: AuryelText.body(
                      fontSize: 13.5,
                      height: 1.35,
                      color: AuryelColors.textCream,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
