import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../analytics/first_party_analytics.dart';
import '../config/app_mode.dart';
import '../config/legal_texts.dart';
import '../data/ai_consent_store.dart';
import '../theme/auryel_theme.dart';
import 'legal_document_screen.dart';

/// Consentement explicite AVANT tout envoi de données à un fournisseur d'IA
/// (App Store Review Guideline 5.1.2(i)). Les noms des prestataires reprennent
/// EXACTEMENT ceux de la politique de confidentialité (`legal_texts.dart`).
///
/// [onAccepted] est appelé après l'enregistrement local de l'accord.
class AiConsentScreen extends StatefulWidget {
  const AiConsentScreen({super.key, required this.onAccepted});

  final VoidCallback onAccepted;

  @override
  State<AiConsentScreen> createState() => _AiConsentScreenState();
}

class _AiConsentScreenState extends State<AiConsentScreen> {
  bool _saving = false;

  Future<void> _accept() async {
    if (_saving) return;
    setState(() => _saving = true);
    await AiConsentStore.recordConsent();
    if (!mounted) return;
    FirstPartyAnalyticsScope.maybeReadOf(context)?.log('ai_consent_accepted');
    widget.onAccepted();
  }

  void _openPrivacy() => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LegalDocumentScreen(
        title: 'Politique de confidentialité',
        body: texteLegal(kPrivacyPolicyInAppText),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const Key('ai-consent-screen'),
        backgroundColor: AuryelColors.backgroundDeep,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: AuryelColors.backgroundGradient,
          ),
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(26, 36, 26, 12),
                    children: [
                      Text(
                        'AVANT DE COMMENCER',
                        textAlign: TextAlign.center,
                        style: AuryelText.overline(
                          color: AuryelColors.goldLight,
                        ).copyWith(letterSpacing: 3),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        coachText(
                          'Ton guide fonctionne avec une intelligence artificielle',
                        ),
                        textAlign: TextAlign.center,
                        style: AuryelText.displaySerif(
                          fontSize: 32,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Pour te répondre, certaines de tes informations sont '
                        'transmises à nos prestataires d’intelligence '
                        'artificielle. Nous avons besoin de ton accord.',
                        textAlign: TextAlign.center,
                        style: AuryelText.bodySecondary(),
                      ),
                      const SizedBox(height: 26),
                      const AiConsentDetails(),
                      Center(
                        child: TextButton(
                          key: const Key('ai-consent-privacy'),
                          onPressed: _openPrivacy,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          child: Text(
                            'Lire la politique de confidentialité',
                            style: AuryelText.body(
                              fontSize: 13,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Bouton toujours visible, même sur un petit écran.
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 8, 26, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 56,
                        child: Material(
                          color: Colors.transparent,
                          borderRadius: BorderRadius.circular(28),
                          child: InkWell(
                            key: const Key('ai-consent-accept'),
                            borderRadius: BorderRadius.circular(28),
                            onTap: _saving ? null : _accept,
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: AuryelColors.goldMetalGradient,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: const Color(0x66FFF3D6),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'J’accepte et je continue',
                                  style: AuryelText.button().copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Les réponses peuvent être inexactes et ne remplacent '
                        'pas l’avis d’un professionnel.',
                        textAlign: TextAlign.center,
                        style: AuryelText.body(
                          fontSize: 11.5,
                          color: AuryelColors.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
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

/// Les trois points de l'accord IA (ce qui est transmis, à qui, ce qui ne
/// change pas). Partagés par [AiConsentScreen] et l'écran d'accord du quiz
/// de découverte : le fond juridique reste UNIQUE.
class AiConsentDetails extends StatelessWidget {
  const AiConsentDetails({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Point(
        icon: PhosphorIconsLight.chatCircleText,
        title: 'Ce qui est transmis',
        text: pourIphone(
          'Tes messages, les photos que tu choisis d’envoyer '
              '(main, tasse) et ce que tu partages sur toi, '
              'comme ton prénom et ta date de naissance.',
          // iPhone : ni main ni tasse (19/11/2026).
          'Tes messages, ce que tu écris pour tes expériences (un rêve, une '
              'relation) et ce que tu partages sur toi, comme ton prénom et '
              'ta date de naissance.',
        ),
      ),
      // 02/12/2026 : une phrase simple ; le détail technique reste
      // accessible sous « En savoir plus » (Apple 5.1.2(i) : prestataires
      // nommés avant l'accord).
      _Point(
        icon: PhosphorIconsLight.cpu,
        title: 'À qui',
        text: coachText(
          'À des services d’intelligence artificielle (OpenAI, Groq, '
          'OpenRouter, fal.ai), seulement pour écrire les réponses de ton '
          'guide.',
        ),
        more: coachText(
          'OpenAI répond en temps normal. Groq et OpenRouter prennent le '
          'relais s’il ne répond pas ; OpenRouter peut passer par un modèle '
          'de Google. fal.ai crée les portraits imaginés de l’Avis de '
          'recherche. Ils ne reçoivent que ce qu’il faut pour répondre.',
        ),
      ),
      _Point(
        icon: PhosphorIconsLight.shieldCheck,
        title: 'Ce qui ne change pas',
        text:
            'Auryel ne vend pas tes données. Tu peux supprimer '
            'ton compte et tes données à tout moment depuis '
            'ton Profil.',
      ),
    ],
  );
}

class _Point extends StatelessWidget {
  const _Point({
    required this.icon,
    required this.title,
    required this.text,
    this.more,
  });

  final IconData icon;
  final String title;
  final String text;

  /// Détail facultatif, déplié par « En savoir plus ».
  final String? more;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: PhosphorIcon(icon, size: 19, color: AuryelColors.goldLight),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AuryelText.cardTitle().copyWith(fontSize: 15)),
              const SizedBox(height: 3),
              Text(text, style: AuryelText.bodySecondary()),
              if (more != null) _EnSavoirPlus(text: more!),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 11/11/2026 (décision juridique de Nathanyel) : plus aucun écran
/// d'information sur l'IA sur Android et le web, les conditions générales
/// suffisent : la porte laisse passer.
///
/// 18/11/2026 : sur iPhone, Apple exige un accord explicite qui nomme les
/// prestataires AVANT tout envoi (règle 5.1.2(i)) : la porte montre
/// [AiConsentScreen] tant que l'accord (version courante) n'est pas donné.
class AiConsentGate extends StatefulWidget {
  const AiConsentGate({super.key, required this.child});

  final Widget child;

  @override
  State<AiConsentGate> createState() => _AiConsentGateState();
}

class _AiConsentGateState extends State<AiConsentGate> {
  /// `null` : lecture de l'accord en cours.
  bool? _accorde;

  @override
  void initState() {
    super.initState();
    if (!aiConsentRequired) {
      _accorde = true;
      return;
    }
    AiConsentStore.hasConsented().then((ok) {
      if (mounted) setState(() => _accorde = ok);
    });
  }

  @override
  Widget build(BuildContext context) {
    final accorde = _accorde;
    if (accorde == true) return widget.child;
    if (accorde == null) {
      return const Scaffold(backgroundColor: AuryelColors.backgroundDeep);
    }
    return AiConsentScreen(onAccepted: () => setState(() => _accorde = true));
  }
}

class _EnSavoirPlus extends StatefulWidget {
  const _EnSavoirPlus({required this.text});

  final String text;

  @override
  State<_EnSavoirPlus> createState() => _EnSavoirPlusState();
}

class _EnSavoirPlusState extends State<_EnSavoirPlus> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GestureDetector(
        key: const Key('ai-consent-more'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Text(
            _open ? 'Masquer' : 'En savoir plus',
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        ),
      ),
      if (_open) ...[
        const SizedBox(height: 4),
        Text(widget.text, style: AuryelText.bodySecondary()),
      ],
    ],
  );
}
