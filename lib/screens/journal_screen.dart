import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/consultation_recap.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart' show PremiumPageHeading;
import '../config/app_mode.dart';

/// Journal des consultations (01/11/2026) : « Ce qu'on retient » de chaque
/// séance, tous guides confondus, la plus récente d'abord. Sous chaque
/// entrée, « C'est arrivé ? » (Oui / En partie / Non) se note plus tard :
/// c'est ce qui montre, avec le temps, ce que les guides ont vu juste.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  List<ConsultationRecap>? _entries;
  bool _error = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final c = ConsultationScope.maybeReadOf(context);
    final entries = await c?.journal();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _error = entries == null;
    });
  }

  Future<void> _setOutcome(ConsultationRecap entry, String? outcome) async {
    final c = ConsultationScope.maybeReadOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final value = entry.outcome == outcome ? null : outcome;
    setState(() {
      _entries = [
        for (final e in _entries ?? const <ConsultationRecap>[])
          e.id == entry.id ? e.withOutcome(value) : e,
      ];
    });
    final ok = await c?.setRecapOutcome(entry.id, value) ?? false;
    if (!ok && mounted) {
      setState(() {
        _entries = [
          for (final e in _entries ?? const <ConsultationRecap>[])
            e.id == entry.id ? entry : e,
        ];
      });
      messenger?.showSnackBar(
        const SnackBar(content: Text('Connexion impossible — réessaie.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8, top: 4),
                    child: IconButton(
                      key: const Key('journal-back'),
                      tooltip: 'Retour',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.arrowLeft,
                        size: 21,
                        color: AuryelColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 0, 24, 6),
                  child: PremiumPageHeading(
                    eyebrow: 'Auryel',
                    title: 'Mon journal',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                  child: Text(
                    coachText(
                      'Ce que tes guides t’ont dit, séance après séance. '
                      'Note plus tard si c’est arrivé.',
                    ),
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  child: entries == null && !_error
                      ? const Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AuryelColors.gold,
                            ),
                          ),
                        )
                      : _error
                      ? _Message(
                          key: const Key('journal-error'),
                          text: 'Ton journal n’a pas pu être chargé.',
                          action: 'Réessayer',
                          onAction: () {
                            setState(() => _error = false);
                            _load();
                          },
                        )
                      : entries!.isEmpty
                      ? _Message(
                          key: const Key('journal-empty'),
                          text: coachText(
                            'Ton journal se remplit après chaque séance '
                            'avec un guide.',
                          ),
                        )
                      : ListView.builder(
                          key: const Key('journal-list'),
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                          itemCount: entries.length,
                          itemBuilder: (context, i) => _EntryCard(
                            entry: entries[i],
                            onOutcome: (o) => _setOutcome(entries[i], o),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(32, 0, 32, 60),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const PhosphorIcon(
            PhosphorIconsThin.notebook,
            size: 46,
            color: AuryelColors.goldLight,
          ),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AuryelText.quote(
              fontSize: 19,
              color: AuryelColors.textSecondary,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: AuryelText.body(
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// « 1 nov. 2026 » à partir du jour de Paris (« 2026-11-01 »).
String journalDayLabel(String day) {
  const months = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  final d = DateTime.tryParse(day);
  if (d == null) return day;
  return '${d.day} ${months[d.month - 1]} ${d.year}';
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.onOutcome});

  final ConsultationRecap entry;
  final ValueChanged<String> onOutcome;

  static const _labels = {'yes': 'Oui', 'partly': 'En partie', 'no': 'Non'};

  @override
  Widget build(BuildContext context) {
    final advisor = advisorByGuideKey(entry.advisorId);
    return Container(
      key: Key('journal-entry-${entry.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (advisor != null)
                Container(
                  width: 34,
                  height: 34,
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.all(1.4),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AuryelColors.goldGradient,
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      advisor.assetPath,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: AuryelColors.surface),
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  advisor?.name ?? coachText('Ton guide'),
                  style: AuryelText.guideName(fontSize: 19),
                ),
              ),
              Text(
                journalDayLabel(entry.day),
                style: AuryelText.body(
                  fontSize: 12,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final p in entry.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                p,
                style: AuryelText.quote(
                  fontSize: 16.5,
                  color: AuryelColors.textCream,
                ),
              ),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'C’est arrivé ?',
                style: AuryelText.body(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AuryelColors.textSecondary,
                ),
              ),
              const Spacer(),
              for (final o in ConsultationRecap.outcomes) ...[
                const SizedBox(width: 6),
                _OutcomeChip(
                  key: Key('journal-outcome-${entry.id}-$o'),
                  label: _labels[o]!,
                  selected: entry.outcome == o,
                  onTap: () => onOutcome(o),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _OutcomeChip extends StatelessWidget {
  const _OutcomeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: 'C’est arrivé : $label',
    excludeSemantics: true,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            gradient: selected ? AuryelColors.goldMetalGradient : null,
            color: selected ? null : AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? AuryelColors.goldLight
                  : AuryelColors.hairlineGold,
            ),
          ),
          child: Text(
            label,
            style: AuryelText.body(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? AuryelColors.backgroundDeep
                  : AuryelColors.textCream,
            ),
          ),
        ),
      ),
    ),
  );
}
