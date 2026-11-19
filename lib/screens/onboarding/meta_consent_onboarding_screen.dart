import '../../analytics/journey.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../analytics/meta_events.dart';
import '../../config/legal_texts.dart';
import '../../state/meta_consent_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/premium_decor.dart';
import '../legal_document_screen.dart';
import '../../config/app_mode.dart';

/// Fin d'inscription : demande d'accord EXPLICITE à la mesure publicitaire
/// Meta. Rien n'est pré-coché, « Refuser » et « Accepter » sont deux boutons
/// identiques (recommandation CNIL), et le choix reste modifiable dans
/// Profil › Confidentialité ([MetaConsentTile]).
///
/// Montré une seule fois par appareil, et seulement si le SDK Meta est
/// configuré au build (sinon la question n'aurait aucun effet).
const String kMetaConsentAppText =
    'Avec ton accord, Auryel indique à Meta (Facebook, Instagram) certaines '
    'étapes de ton parcours : installation, inscription, consultation, page '
    'Premium, abonnement. Cela sert à mesurer l’efficacité de nos publicités.';
const String kMetaConsentAppDetail =
    'Cela inclut l’identifiant publicitaire du téléphone. Tes messages et tes '
    'tirages ne sont pas transmis à Meta. C’est facultatif et ne change rien '
    'à ton accès à Auryel. Modifiable à tout moment dans Profil › '
    'Confidentialité.';

/// Version web (30/10/2026) : pixel Meta et son cookie, après accord.
const String kMetaConsentWebText =
    'Avec ton accord, Auryel indique à Meta (Facebook, Instagram) certaines '
    'étapes de ton parcours : inscription, consultation, page Premium, '
    'abonnement. Cela sert à mesurer l’efficacité de nos publicités.';
const String kMetaConsentWebDetail =
    'Un cookie Meta est alors déposé dans ton navigateur. Tes messages et tes '
    'tirages ne sont pas transmis à Meta. C’est facultatif et ne change rien '
    'à ton accès à Auryel. Modifiable à tout moment dans Profil › '
    'Confidentialité.';

class MetaConsentOnboardingScreen extends StatefulWidget {
  const MetaConsentOnboardingScreen({super.key, this.afterSignup = false});

  /// `true` juste après une inscription : l'événement `onboarding_completed`
  /// est parti AVANT l'accord (donc nulle part) ; on le transmet une fois
  /// l'accord donné.
  final bool afterSignup;

  static const String askedPrefsKey = 'auryel_meta_consent_asked_v1';

  /// Inscription terminée mais accord pas encore répondu (onglet fermé sur
  /// cet écran) : `CompleteRegistration` reste à transmettre si l'accord
  /// arrive à une visite suivante.
  static const String registrationPendingKey =
      'auryel_meta_registration_pending_v1';

  static bool _open = false;

  /// Ouvre l'écran si : Meta configuré, accord pas encore donné, pas de
  /// réponse enregistrée sur cet appareil. `true` s'il s'est affiché. La
  /// question n'est marquée « posée » qu'une fois répondue : fermer l'onglet
  /// sur cet écran ne l'enterre plus. Ne bloque jamais la suite.
  static Future<bool> maybeShowOnce(
    BuildContext context, {
    bool afterSignup = false,
  }) async {
    final controller = AnalyticsScope.consentOf(context);
    final events = AnalyticsScope.eventsOf(context);
    if (_open ||
        controller == null ||
        events is NoopMetaEvents ||
        controller.granted) {
      return false;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(askedPrefsKey) ?? false) return false;
      if (afterSignup) await prefs.setBool(registrationPendingKey, true);
    } catch (_) {
      return false;
    }
    if (!context.mounted || _open) return false;
    _open = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MetaConsentOnboardingScreen(afterSignup: afterSignup),
        ),
      );
    } finally {
      _open = false;
    }
    return true;
  }

  @override
  State<MetaConsentOnboardingScreen> createState() =>
      _MetaConsentOnboardingScreenState();
}

class _MetaConsentOnboardingScreenState
    extends State<MetaConsentOnboardingScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('mesure_pub', 27);
  }

  bool _busy = false;

  Future<void> _choose(bool granted) async {
    if (_busy) return;
    setState(() => _busy = true);
    final controller = AnalyticsScope.consentOf(context);
    final events = AnalyticsScope.eventsOf(context);
    var registrationPending = widget.afterSignup;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(MetaConsentOnboardingScreen.askedPrefsKey, true);
      registrationPending =
          registrationPending ||
          (prefs.getBool(MetaConsentOnboardingScreen.registrationPendingKey) ??
              false);
      await prefs.remove(MetaConsentOnboardingScreen.registrationPendingKey);
    } catch (_) {
      /* jamais bloquant */
    }
    // Compté chez nous : taux d'accord, sans contenu ni donnée personnelle.
    Journey.step(granted ? 'mesure_pub_accepte' : 'mesure_pub_refuse', 27);
    if (granted && controller != null) {
      await controller.setGranted(true);
      if (registrationPending) await events.logOnboardingCompleted();
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _openPrivacy() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LegalDocumentScreen(
          title: 'Confidentialité',
          body: texteLegal(kPrivacyPolicyInAppText),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: NightSkyBackground()),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 96,
                                  height: 96,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AuryelColors.hairlineGold,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AuryelColors.haloViolet
                                            .withValues(alpha: 0.6),
                                        blurRadius: 50,
                                      ),
                                    ],
                                  ),
                                  child: const PhosphorIcon(
                                    PhosphorIconsLight.megaphone,
                                    size: 40,
                                    color: AuryelColors.goldLight,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                              Text(
                                'Aider Auryel à se faire connaître ?',
                                textAlign: TextAlign.center,
                                style: AuryelText.displaySerif(
                                  fontSize: 32,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                kIsWeb
                                    ? kMetaConsentWebText
                                    : kMetaConsentAppText,
                                textAlign: TextAlign.center,
                                style: AuryelText.bodyText(),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                kIsWeb
                                    ? kMetaConsentWebDetail
                                    : kMetaConsentAppDetail,
                                textAlign: TextAlign.center,
                                style: AuryelText.bodySecondary(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _ChoiceButton(
                            label: 'Refuser',
                            onTap: _busy ? null : () => _choose(false),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ChoiceButton(
                            label: 'Accepter',
                            onTap: _busy ? null : () => _choose(true),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _openPrivacy,
                      child: const Text('En savoir plus'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Les deux choix ont EXACTEMENT le même style (refuser aussi simple
/// qu'accepter).
class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      foregroundColor: AuryelColors.goldLight,
      side: const BorderSide(color: AuryelColors.gold),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
    ),
    child: Text(label, style: AuryelText.button(color: AuryelColors.goldLight)),
  );
}
