import '../../analytics/journey.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/guide_assignment.dart';
import '../../data/portrait_variant.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/main_nav_shell.dart';
import 'account_creation_screen.dart';
import 'guide_welcome_screen.dart';
import 'onboarding_activation_screen.dart';
import '../ai_consent_screen.dart';
import '../../widgets/premium_decor.dart';
import '../../web/wa_arrival.dart';
import '../../widgets/icones_gravees.dart';
import '../../config/app_mode.dart';

/// Attribution déterministe, révélation du guide, puis sauvegarde par compte.
/// Aucun guide n'est montré comme attribué avant la fin de l'animation.
class GuideAssignmentEntryScreen extends StatefulWidget {
  const GuideAssignmentEntryScreen({super.key});

  @override
  State<GuideAssignmentEntryScreen> createState() =>
      _GuideAssignmentEntryScreenState();
}

enum _AssignmentPhase { preparing, needsAccount, revealing, revealed, failed }

class _GuideAssignmentEntryScreenState
    extends State<GuideAssignmentEntryScreen> {
  final _engine = const GuideAssignmentEngine();
  _AssignmentPhase _phase = _AssignmentPhase.preparing;
  GuideAssignmentResult? _result;
  int _previewIndex = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    Journey.step('guide_attribue', 21);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  /// Ordre (09/10/2026) : le compte se crée AVANT la révélation, pour que le
  /// guide ne se présente qu'une fois, sur sa fiche ([GuideWelcomeScreen]).
  bool get _signedIn {
    final auth = AuthScope.maybeOf(context);
    return auth != null &&
        (auth.status == AuthStatus.signedIn ||
            auth.status == AuthStatus.networkError);
  }

  /// Compte prêt = session ouverte ET profil d'inscription envoyé (clôture
  /// locale faite par l'étape compte). Une session Google ouverte depuis la
  /// connexion, sans profil encore, repasse par l'étape compte (synchro auto).
  bool get _accountReady =>
      _signedIn && AuryelStateScope.of(context).onboardingCompleted;

  Future<void> _prepare() async {
    if (!mounted) return;
    final state = AuryelStateScope.of(context);
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);

    // Après interruption, une attribution déjà révélée est immuable. Une
    // attribution calculée mais pas encore révélée est reprise à l'identique.
    final savedAdvisor = advisorByNameOrNull(state.selectedAdvisor);
    final savedVariant = state.portraitVariantId;
    if (savedAdvisor != null && savedVariant != null && state.guideRevealed) {
      _result = GuideAssignmentResult(
        guideKey: savedAdvisor.guideKey,
        portraitVariantId: savedVariant,
        reason: 'resumed_revealed_assignment',
      );
      if (_accountReady) {
        _openGuideWelcome();
      } else {
        setState(() => _phase = _AssignmentPhase.needsAccount);
        await _openAccount();
      }
      return;
    }

    GuideAssignmentResult result;
    _waShortcut = false;
    // Arrivée par l'accueil WhatsApp : le guide de la conversation est
    // imposé (pas d'attribution par prénom / date). Changeable ensuite.
    final wa = WaArrival.invite.value;
    final waAdvisor = wa == null ? null : advisorByGuideKey(wa.guideKey);
    if (waAdvisor != null) {
      final keepVariant =
          savedAdvisor?.guideKey == waAdvisor.guideKey && savedVariant != null;
      final variantId = keepVariant
          ? savedVariant
          : portraitVariantFor(waAdvisor.guideKey, null)!.id;
      result = GuideAssignmentResult(
        guideKey: waAdvisor.guideKey,
        portraitVariantId: variantId,
        reason: 'whatsapp_invite',
      );
      _waShortcut = true;
      if (!keepVariant) {
        await state.setAssignment(
          advisorName: waAdvisor.name,
          variantId: variantId,
        );
      }
    } else if (savedAdvisor != null && savedVariant != null) {
      result = GuideAssignmentResult(
        guideKey: savedAdvisor.guideKey,
        portraitVariantId: savedVariant,
        reason: 'resumed_assignment',
      );
    } else {
      final birthDate = state.birthDate;
      if (birthDate == null) {
        setState(() {
          _phase = _AssignmentPhase.failed;
          _error = 'Ton profil n’est pas encore complet.';
        });
        return;
      }
      result = _engine.assign(birthDate: birthDate, firstName: state.firstName);
      final advisor = advisorByGuideKey(result.guideKey);
      if (advisor == null) {
        setState(() {
          _phase = _AssignmentPhase.failed;
          _error = coachText('Ton guide n’a pas pu être préparé. Réessaie.');
        });
        return;
      }
      await state.setAssignment(
        advisorName: advisor.name,
        variantId: result.portraitVariantId,
      );
    }

    _result = result;
    await state.setOnboardingStep('assignment');
    unawaited(analytics?.log('advisor_assignment_started'));
    if (!mounted) return;
    if (!_accountReady) {
      setState(() => _phase = _AssignmentPhase.needsAccount);
      await _openAccount();
      return;
    }
    if (_waShortcut) {
      await _finishWaShortcut();
      return;
    }
    await _reveal();
  }

  /// Arrivée WhatsApp : guide déjà connu (celui de la conversation). Ni
  /// animation de tirage, ni fiche de présentation : droit dans la 1re
  /// discussion, qui reprend le fil.
  bool _waShortcut = false;

  Future<void> _finishWaShortcut() async {
    final state = AuryelStateScope.of(context);
    await state.markGuideRevealed();
    if (!mounted) return;
    WaArrival.onboardedThisSession = true;
    setState(() => _phase = _AssignmentPhase.revealed);
    _openConsultation();
  }

  Future<void> _reveal() async {
    final result = _result;
    if (!mounted || result == null) return;
    final state = AuryelStateScope.of(context);
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    // État de départ volontairement neutre : aucune personne n'apparaît avant
    // que le mouvement ne commence, donc aucun faux aperçu de Séléna.
    setState(() => _phase = _AssignmentPhase.preparing);
    await Future<void>.delayed(const Duration(milliseconds: 420));
    if (!mounted) return;
    setState(() => _phase = _AssignmentPhase.revealing);
    final target = kAdvisors.indexWhere((a) => a.guideKey == result.guideKey);
    if (target < 0) {
      setState(() {
        _phase = _AssignmentPhase.failed;
        _error = coachText('Ton guide n’a pas pu être retrouvé.');
      });
      return;
    }
    final count = target + kAdvisors.length;
    for (var i = 0; i <= count; i++) {
      final progress = i / count;
      final delay = i < count ? 58 + (progress * progress * 190).round() : 420;
      await Future<void>.delayed(Duration(milliseconds: delay));
      if (!mounted) return;
      setState(() => _previewIndex = i % kAdvisors.length);
    }
    if (!mounted) return;
    setState(() => _phase = _AssignmentPhase.revealed);
    await state.markGuideRevealed();
    unawaited(analytics?.log('advisor_intro_opened'));
    // Un court temps sur le nom, puis la fiche : la SEULE présentation.
    await Future<void>.delayed(const Duration(milliseconds: 1600));
    if (mounted) _openGuideWelcome();
  }

  Future<void> _openAccount() async {
    await AuryelStateScope.of(context).setOnboardingStep('account');
    if (!mounted) return;
    final result = await Navigator.of(context).push<AccountCreationResult>(
      MaterialPageRoute(
        builder: (_) => const AccountCreationScreen(returnToAssignment: true),
      ),
    );
    if (!mounted) return;
    if (result == AccountCreationResult.created) {
      await AuryelStateScope.of(context).setOnboardingStep('assignment');
      if (!mounted) return;
      if (_waShortcut) {
        await _finishWaShortcut();
        return;
      }
      if (AuryelStateScope.of(context).guideRevealed) {
        _openGuideWelcome();
      } else {
        await _reveal();
      }
      return;
    }
    if (result == AccountCreationResult.existingAccount) {
      // Compte existant : son guide (profil serveur) fait autorité.
      final state = AuryelStateScope.of(context);
      final serverAdvisor = advisorByNameOrNull(state.selectedAdvisor);
      final variant = state.portraitVariantId;
      if (serverAdvisor != null && variant != null) {
        _result = GuideAssignmentResult(
          guideKey: serverAdvisor.guideKey,
          portraitVariantId: variant,
          reason: 'existing_account_server_profile',
        );
        _openGuideWelcome();
      } else {
        setState(() {
          _phase = _AssignmentPhase.needsAccount;
          _error = coachText(
            'Le guide de ton compte n’a pas pu être confirmé.',
          );
        });
      }
      return;
    }
    // Retour arrière depuis la création de compte : on reste ici.
    setState(() => _phase = _AssignmentPhase.needsAccount);
  }

  String _reason(AuryelState state, String guideName) {
    final firstName = (state.firstName ?? '').trim();
    final who = firstName.isEmpty ? 'Ton prénom' : 'Ton prénom, $firstName,';
    return '$who et ta date de naissance ont guidé ce choix. '
        'Dès ton premier échange, $guideName te partagera ses premières '
        'intuitions sur toi.';
  }

  /// Compte créé : le guide se présente sur sa fiche (vocal + choix).
  void _openGuideWelcome() {
    final result = _result;
    final advisor = result == null ? null : advisorByGuideKey(result.guideKey);
    if (result == null || advisor == null) {
      _openConsultation();
      return;
    }
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'advisor_assigned',
        properties: {
          'advisor_id': result.guideKey,
          'portrait_variant_id': result.portraitVariantId,
        },
      ),
    );
    // Quiz de découverte : le guide s'est déjà présenté (choisi à la fin du
    // quiz) -> activations, puis la discussion sur le sujet choisi. Compte
    // existant avec un autre guide : fiche habituelle.
    final quiz = AuryelStateScope.of(context).quizAnswers;
    if (quiz != null && quiz.chosenGuide == advisor.guideKey) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => OnboardingActivationScreen(
            advisor: advisor,
            portraitVariantId: result.portraitVariantId,
          ),
        ),
        (route) => false,
      );
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => GuideWelcomeScreen(
          advisor: advisor,
          portraitVariantId: result.portraitVariantId,
        ),
      ),
      (route) => false,
    );
  }

  void _openConsultation() {
    if (_phase != _AssignmentPhase.revealed) return;
    final auth = AuthScope.maybeOf(context);
    if (auth == null ||
        (auth.status != AuthStatus.signedIn &&
            auth.status != AuthStatus.networkError)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(coachText('Crée ton compte pour retrouver ton guide.')),
        ),
      );
      return;
    }
    final result = _result!;
    final advisor = advisorByGuideKey(result.guideKey);
    if (advisor == null) return;
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'advisor_assigned',
        properties: {
          'advisor_id': result.guideKey,
          'portrait_variant_id': result.portraitVariantId,
        },
      ),
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        // Garde-fou : parcours repris directement à cette étape (app fermée
        // avant l'accord IA) -> l'accord est demandé avant la 1re consultation.
        builder: (_) => AiConsentGate(
          child: MainNavShell(
            initialTabIndex: kTabConsultation,
            initialConsultationAdvisorId: result.guideKey,
            initialConsultationPortraitVariantId: result.portraitVariantId,
            initialConsultationOnboardingEntry: true,
          ),
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AuryelStateScope.of(context);
    final result = _result;
    final advisor = result == null ? null : advisorByGuideKey(result.guideKey);
    final revealed = _phase == _AssignmentPhase.revealed && advisor != null;
    final variant = advisor == null
        ? null
        : portraitVariantFor(advisor.guideKey, result?.portraitVariantId);
    final spinning = _phase == _AssignmentPhase.revealing;
    final compactHeight = MediaQuery.sizeOf(context).height < 650;
    // Jamais de portrait avant la révélation (ni pendant la création du
    // compte) : aucun aperçu du guide tiré.
    final selectedVariant = spinning
        ? portraitVariantFor(kAdvisors[_previewIndex].guideKey, null)
        : revealed
        ? variant
        : null;

    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AuryelColors.backgroundGradient,
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: NightSkyBackground()),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 24, 26, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'AURYEL',
                              textAlign: TextAlign.center,
                              style: AuryelText.displaySerif(
                                fontSize: 16,
                                weight: 600,
                                letterSpacing: 6.5,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                            const Spacer(),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 320),
                              child: SizedBox(
                                key: ValueKey(
                                  spinning
                                      ? 'portrait-${kAdvisors[_previewIndex].guideKey}'
                                      : revealed
                                      ? 'revealed-${variant?.id}'
                                      : 'neutral',
                                ),
                                child: selectedVariant == null
                                    ? SizedBox(
                                        height: compactHeight ? 200 : 290,
                                        child: const Center(
                                          child: IconeGravee(
                                            IconeAuryel.etoile,
                                            taille: 22,
                                            couleur: AuryelColors.goldLight,
                                          ),
                                        ),
                                      )
                                    : Center(
                                        child: GuideArch(
                                          portraitAsset:
                                              selectedVariant.assetPath,
                                          maxWidth: compactHeight ? 160 : 220,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            Text(
                              revealed
                                  ? coachText('Voici ton guide.')
                                  : 'Bienvenue dans Auryel.',
                              textAlign: TextAlign.center,
                              style: revealed
                                  ? AuryelText.quote(fontSize: 19)
                                  : AuryelText.displaySerif(fontSize: 30),
                            ),
                            if (revealed) ...[
                              const SizedBox(height: 4),
                              Text(
                                advisor.name,
                                textAlign: TextAlign.center,
                                style: AuryelText.guideName(),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _guideLine(advisor.guideKey),
                                textAlign: TextAlign.center,
                                style: AuryelText.quote(fontSize: 18),
                              ),
                              const SizedBox(height: 16),
                              const StarOrnament(),
                              const SizedBox(height: 14),
                              Text(
                                _reason(state, advisor.name),
                                textAlign: TextAlign.center,
                                style: AuryelText.bodySecondary(),
                              ),
                            ] else ...[
                              const SizedBox(height: 12),
                              Text(
                                spinning
                                    ? 'Les présences se dessinent…'
                                    : _phase == _AssignmentPhase.needsAccount
                                    ? coachText(
                                        'Crée ton espace pour rencontrer ton guide.',
                                      )
                                    : _phase == _AssignmentPhase.preparing
                                    ? coachText(
                                        'Ton guide prend forme à partir de ton prénom et de ta date de naissance.',
                                      )
                                    : 'La rencontre n’a pas pu être préparée.',
                                textAlign: TextAlign.center,
                                style: AuryelText.quote(fontSize: 18),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 18),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: AuryelText.body(
                                  color: AuryelColors.goldLight,
                                ),
                              ),
                            ],
                            const Spacer(),
                            const SizedBox(height: 18),
                            if (revealed)
                              // La fiche s'ouvre seule ; bouton de secours.
                              _ActionButton(
                                label: 'Rencontrer ${advisor.name}',
                                onPressed: _openGuideWelcome,
                              )
                            else if (_phase == _AssignmentPhase.needsAccount)
                              _ActionButton(
                                label: 'Créer mon espace',
                                onPressed: _openAccount,
                              )
                            else if (_phase == _AssignmentPhase.failed)
                              _ActionButton(
                                label: 'Reprendre mon profil',
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                              )
                            else
                              const SizedBox(height: 56),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _guideLine(String guideKey) {
    switch (guideKey) {
      case 'selena':
        return 'Une présence douce pour laisser venir ce qui compte.';
      case 'luna':
        return 'Une présence patiente pour avancer sans te brusquer.';
      case 'maia':
        return 'Une présence claire pour retrouver ton axe.';
      case 'thea':
        return 'Une présence vive pour remettre du mouvement.';
      case 'cassandre':
        return 'Une présence attentive pour regarder plus loin.';
      case 'myriam':
        return 'Une présence franche pour nommer l’essentiel.';
      case 'orion':
        return 'Une présence ouverte pour élargir ton regard.';
      case 'ezra':
        return 'Une présence posée pour relier les signes.';
      case 'kael':
        return 'Une présence solide pour passer à l’action.';
      case 'raphael':
        return 'Une présence lumineuse pour retrouver confiance.';
      default:
        return 'Une présence pour garder le fil de ton histoire.';
    }
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: 56,
        // Ombre hors du Material (sinon coupée en rectangle sombre).
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [
              BoxShadow(
                color: AuryelColors.gold.withValues(alpha: 0.25),
                blurRadius: 26,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: AuryelColors.goldMetalGradient,
                  borderRadius: radius,
                  border: Border.all(color: const Color(0x66FFF3D6)),
                ),
                child: Center(
                  child: Text(
                    label,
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
      ),
    );
  }
}
