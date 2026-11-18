import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/consultation_recap.dart';
import '../screens/journal_screen.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'advisors_carousel.dart';
import 'icones_gravees.dart';

/// Fin de séance (01/11/2026) : en quittant une discussion où la personne a
/// écrit, une feuille « Ce qu'on retient » (2 ou 3 phrases du guide, gardées
/// dans le journal) et « Ça t'a aidé ? ». Une fois par fil et par jour, jamais
/// en détresse (le serveur ne renvoie alors aucun résumé et l'app ne demande
/// rien).
class SessionEndSheet {
  SessionEndSheet._();

  static String _key(String consultationId, DateTime now) =>
      'session_end_${consultationId}_'
      '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';

  /// `true` si la feuille n'a pas encore été montrée aujourd'hui pour ce fil.
  static Future<bool> shouldShow(String consultationId, {DateTime? now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return !(prefs.getBool(_key(consultationId, now ?? DateTime.now())) ??
          false);
    } catch (_) {
      return false;
    }
  }

  static Future<void> _markShown(String consultationId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key(consultationId, DateTime.now()), true);
    } catch (_) {
      // Préférences indisponibles : on redemandera au plus une fois de plus.
    }
  }

  static Future<void> show(
    BuildContext context, {
    required AdvisorInfo advisor,
    required String consultationId,
  }) async {
    final controller = ConsultationScope.maybeReadOf(context);
    if (controller == null || controller.distress) return;
    unawaited(_markShown(consultationId));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AuryelColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _SessionEndBody(
        advisor: advisor,
        consultationId: consultationId,
        controller: controller,
      ),
    );
  }
}

class _SessionEndBody extends StatefulWidget {
  const _SessionEndBody({
    required this.advisor,
    required this.consultationId,
    required this.controller,
  });

  final AdvisorInfo advisor;
  final String consultationId;
  final ConsultationController controller;

  @override
  State<_SessionEndBody> createState() => _SessionEndBodyState();
}

class _SessionEndBodyState extends State<_SessionEndBody> {
  late final Future<ConsultationRecap?> _recap = widget.controller.recapOf(
    widget.consultationId,
  );
  bool? _helpful;

  Future<void> _answer(bool helpful) async {
    if (_helpful != null) return;
    setState(() => _helpful = helpful);
    unawaited(
      widget.controller.sendFeedback(widget.consultationId, helpful: helpful),
    );
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.advisor.name;
    // Barre de navigation Android (bord à bord) : sans cette marge, les
    // boutons passaient dessous et ne répondaient plus (02/11/2026).
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return SingleChildScrollView(
      key: const Key('session-end-sheet'),
      padding: EdgeInsets.fromLTRB(22, 10, 22, 22 + bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AuryelColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                padding: const EdgeInsets.all(1.6),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AuryelColors.goldGradient,
                ),
                child: ClipOval(
                  child: Image.asset(
                    widget.advisor.assetPath,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: AuryelColors.surface),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Ce qu’on retient',
                  style: AuryelText.displaySerif(fontSize: 26),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FutureBuilder<ConsultationRecap?>(
            future: _recap,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return Padding(
                  key: const Key('session-end-loading'),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AuryelColors.gold,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$name relit votre échange…',
                        style: AuryelText.body(
                          fontSize: 13,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final recap = snap.data;
              if (recap == null) {
                return Text(
                  '$name garde le fil de votre échange pour la prochaine fois.',
                  style: AuryelText.body(
                    fontSize: 14,
                    color: AuryelColors.textSecondary,
                  ),
                );
              }
              return Column(
                key: const Key('session-end-recap'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final p in recap.points)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: IconeGravee(
                              IconeAuryel.etoile,
                              taille: 12,
                              couleur: AuryelColors.gold,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              p,
                              style: AuryelText.quote(
                                fontSize: 17,
                                color: AuryelColors.textCream,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  TextButton(
                    key: const Key('session-end-journal'),
                    style: TextButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        MaterialPageRoute<void>(
                          builder: (_) => const JournalScreen(),
                        ),
                      );
                    },
                    child: Text(
                      'Gardé dans mon journal ›',
                      style: AuryelText.body(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: AuryelColors.glassBorder),
          const SizedBox(height: 14),
          Text(
            _helpful == null
                ? 'Ce moment avec $name t’a aidé ?'
                : 'Merci, c’est noté.',
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ThumbButton(
                key: const Key('session-end-helpful-yes'),
                icon: PhosphorIconsRegular.thumbsUp,
                label: 'Oui',
                selected: _helpful == true,
                onTap: () => _answer(true),
              ),
              const SizedBox(width: 14),
              _ThumbButton(
                key: const Key('session-end-helpful-no'),
                icon: PhosphorIconsRegular.thumbsDown,
                label: 'Pas vraiment',
                selected: _helpful == false,
                onTap: () => _answer(false),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('session-end-close'),
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(
              'Fermer',
              style: AuryelText.body(
                fontSize: 13.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThumbButton extends StatelessWidget {
  const _ThumbButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(999),
    child: InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AuryelColors.gold.withValues(alpha: 0.22)
              : AuryelColors.glassSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? AuryelColors.goldLight
                : AuryelColors.hairlineGold,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PhosphorIcon(icon, size: 17, color: AuryelColors.goldLight),
            const SizedBox(width: 7),
            Text(
              label,
              style: AuryelText.body(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
