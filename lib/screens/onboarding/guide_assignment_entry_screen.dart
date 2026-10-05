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

/// Attribution du guide puis révélation. Le résultat est calculé avant toute
/// animation ; la séquence visuelle ne choisit jamais un guide.
class GuideAssignmentEntryScreen extends StatefulWidget {
  const GuideAssignmentEntryScreen({super.key});

  @override
  State<GuideAssignmentEntryScreen> createState() =>
      _GuideAssignmentEntryScreenState();
}

enum _AssignmentPhase { ready, persisting, revealing, revealed, failed }

class _GuideAssignmentEntryScreenState
    extends State<GuideAssignmentEntryScreen> {
  final _engine = const GuideAssignmentEngine();
  _AssignmentPhase _phase = _AssignmentPhase.ready;
  GuideAssignmentResult? _result;
  int _previewIndex = 0;
  String? _error;

  Future<void> _start() async {
    if (_phase != _AssignmentPhase.ready && _phase != _AssignmentPhase.failed) {
      return;
    }
    final state = AuryelStateScope.of(context);
    final birthDate = state.birthDate;
    final signals = state.profileSignals;
    if (birthDate == null || !signals.isComplete) {
      setState(() {
        _phase = _AssignmentPhase.failed;
        _error = 'Ton profil n’est pas encore complet.';
      });
      return;
    }
    final result = _engine.assign(signals: signals, birthDate: birthDate);
    final advisor = advisorByGuideKey(result.guideKey)!;
    state.setAssignment(
      advisorName: advisor.name,
      variantId: result.portraitVariantId,
    );
    _result = result;
    _error = null;
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)
          ?.log('advisor_assignment_started'),
    );

    final auth = AuthScope.maybeOf(context);
    if (auth == null) {
      // Montage isolé (tests / preview) : l'animation reste vérifiable, mais
      // aucune écriture serveur n'est prétendue.
      await _reveal();
      return;
    }
    if (auth.status != AuthStatus.signedIn &&
        auth.status != AuthStatus.networkError) {
      final created = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => const AccountCreationScreen(returnToAssignment: true),
        ),
      );
      if (!mounted) return;
      if (created != true) {
        setState(() => _phase = _AssignmentPhase.ready);
        return;
      }
      await _reveal();
      return;
    }
    await _persistAndReveal(auth);
  }

  Future<void> _persistAndReveal(AuthController auth) async {
    final state = AuryelStateScope.of(context);
    final result = _result!;
    setState(() => _phase = _AssignmentPhase.persisting);
    final advisor = advisorByGuideKey(result.guideKey)!;
    final firstName = (state.firstName ?? '').trim();
    final birth = state.birthDate;
    if (firstName.isEmpty || birth == null) {
      setState(() {
        _phase = _AssignmentPhase.failed;
        _error = 'Ton identité n’est pas encore complète.';
      });
      return;
    }
    final outcome = await auth.syncProfile(
      guide: advisor.guideKey,
      prenom: firstName,
      dateNaissance: _isoDate(birth),
      portraitVariantId: result.portraitVariantId,
    );
    if (!mounted) return;
    if (outcome != ProfileSyncOutcome.ok) {
      setState(() {
        _phase = _AssignmentPhase.failed;
        _error =
            'Connexion impossible. Ton guide n’a pas encore été enregistré.';
      });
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
    await _reveal();
  }

  Future<void> _reveal() async {
    if (!mounted) return;
    setState(() {
      _phase = _AssignmentPhase.revealing;
      _previewIndex = 0;
    });
    final result = _result!;
    final target = kAdvisors.indexWhere((a) => a.guideKey == result.guideKey);
    final count = target < 0 ? 0 : target + kAdvisors.length;
    for (var i = 0; i <= count; i++) {
      final progress = count == 0 ? 1.0 : i / count;
      final delay = i < count ? 58 + (progress * progress * 190).round() : 420;
      await Future<void>.delayed(Duration(milliseconds: delay));
      if (!mounted) return;
      setState(() => _previewIndex = i % kAdvisors.length);
    }
    if (!mounted) return;
    setState(() => _phase = _AssignmentPhase.revealed);
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)
          ?.log('advisor_intro_opened'),
    );
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  void _openConsultation() {
    if (_phase != _AssignmentPhase.revealed) return;
    final auth = AuthScope.maybeOf(context);
    if (auth == null ||
        (auth.status != AuthStatus.signedIn &&
            auth.status != AuthStatus.networkError)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crée ton compte pour retrouver ton guide.'),
        ),
      );
      return;
    }
    final result = _result!;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => MainNavShell(
          initialTabIndex: kTabConsultation,
          initialConsultationAdvisorId: result.guideKey,
          initialConsultationPortraitVariantId: result.portraitVariantId,
          initialConsultationOnboardingEntry: true,
        ),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final advisor = result == null ? null : advisorByGuideKey(result.guideKey);
    final preview = _phase == _AssignmentPhase.revealed && advisor != null
        ? advisor
        : kAdvisors[_previewIndex];
    final variant = advisor == null
        ? null
        : portraitVariantFor(advisor.guideKey, result?.portraitVariantId);
    final previewVariant = portraitVariantFor(preview.guideKey, null);
    final assigning =
        _phase == _AssignmentPhase.persisting ||
        _phase == _AssignmentPhase.revealing;
    final revealed = _phase == _AssignmentPhase.revealed && advisor != null;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 30, 26, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                child: SizedBox(
                  key: ValueKey(
                    revealed
                        ? variant?.id ?? preview.guideKey
                        : preview.guideKey,
                  ),
                  height: 270,
                  child: (revealed ? variant : previewVariant) == null
                      ? const SizedBox.shrink()
                      : Image.asset(
                          (revealed ? variant : previewVariant)!.assetPath,
                          fit: BoxFit.contain,
                        ),
                ),
              ),
              const SizedBox(height: 30),
              Text(
                revealed
                    ? 'Voici ton guide.'
                    : 'Auryel cherche la bonne présence.',
                textAlign: TextAlign.center,
                style: AuryelText.display(fontSize: 26, height: 1.2),
              ),
              const SizedBox(height: 12),
              Text(
                revealed
                    ? '${advisor.name}\n${_guideLine(advisor.guideKey)}'
                    : (assigning ? 'La rencontre se dessine…' : preview.name),
                textAlign: TextAlign.center,
                style: AuryelText.body(fontSize: 15, height: 1.5),
              ),
              if (_error != null) ...[
                const SizedBox(height: 18),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AuryelText.body(color: AuryelColors.goldLight),
                ),
              ],
              const Spacer(),
              if (!revealed)
                _ActionButton(
                  label:
                      _phase == _AssignmentPhase.ready ||
                          _phase == _AssignmentPhase.failed
                      ? 'Découvrir mon guide'
                      : 'Attribution…',
                  enabled: !assigning,
                  onPressed: _start,
                )
              else
                _ActionButton(
                  label: 'Démarrer ma consultation',
                  enabled: true,
                  onPressed: _openConsultation,
                ),
            ],
          ),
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
  const _ActionButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      ElevatedButton(onPressed: enabled ? onPressed : null, child: Text(label));
}
