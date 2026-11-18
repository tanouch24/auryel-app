import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../api/rewards_api.dart';
import '../config/app_mode.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/action_feedback.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import 'compatibility_screen.dart';
import 'consultation_screen.dart';

/// « Mes proches » (11/10/2026) : les personnes qui comptent, connues du
/// guide. Depuis chacune : compatibilité, en parler au guide, inviter.
class RelativesScreen extends StatefulWidget {
  const RelativesScreen({super.key});

  @override
  State<RelativesScreen> createState() => _RelativesScreenState();
}

class _RelativesScreenState extends State<RelativesScreen> {
  List<Relative>? _items;
  bool _error = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items == null && !_error) _load();
  }

  Future<(RewardsApi, String)?> _api() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return null;
    final token = await auth.currentToken();
    if (token == null || token.isEmpty) return null;
    return (api, token);
  }

  Future<void> _load() async {
    try {
      final a = await _api();
      if (a == null) throw StateError('no api');
      final list = await a.$1.listRelatives(a.$2);
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _add() async {
    final result = await showModalBottomSheet<_NewRelative>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AddRelativeSheet(),
    );
    if (result == null || !mounted) return;
    try {
      final a = await _api();
      if (a == null) return;
      final r = await a.$1.addRelative(
        a.$2,
        name: result.name,
        relation: result.relation,
        birthDate: result.birthDate,
      );
      if (mounted) setState(() => _items = [...?_items, r]);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible d’ajouter ce proche pour le moment.'),
        ),
      );
    }
  }

  Future<void> _delete(Relative r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Retirer ${r.name} ?'),
        content: Text(coachText('Ton guide ne s’en souviendra plus.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final a = await _api();
      if (a == null) return;
      await a.$1.deleteRelative(a.$2, r.id);
      if (mounted) {
        setState(() => _items = _items?.where((x) => x.id != r.id).toList());
      }
    } catch (_) {
      if (mounted) {
        showRetrySnackBar(
          context,
          'Impossible de retirer ce proche. Réessaie.',
        );
      }
    }
  }

  void _compat(Relative r) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          CompatibilityScreen(initialName: r.name, initialRelation: r.relation),
    ),
  );

  void _talk(Relative r) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ConsultationScreen(
        showBack: true,
        pendingContext: r.relation.isEmpty
            ? 'J’aimerais te parler de ${r.name}.'
            : 'J’aimerais te parler de ${r.name} (${r.relation}).',
      ),
    ),
  );

  void _invite(Relative r) => SharePlus.instance.share(
    ShareParams(
      text: coachText(
        '${r.name}, je t’ai pensé·e en découvrant Auryel : un guide '
        'personnel qui garde le fil de tes échanges. 3 réponses offertes '
        'pour commencer → ${storeLink()}',
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
              children: [
                Text(
                  'AURYEL · MES PROCHES',
                  style: AuryelText.overline(color: AuryelColors.goldLight)
                      .copyWith(fontSize: 10, letterSpacing: 2.6),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ceux qui comptent',
                  style: AuryelText.displaySerif(fontSize: 34, height: 1.05),
                ),
                const SizedBox(height: 6),
                Text(
                  coachText(
                    'Présente-les à ton guide : il saura de qui tu parles, et '
                    'tu pourras explorer votre compatibilité.',
                  ),
                  style: AuryelText.body(
                    fontSize: 14,
                    height: 1.4,
                    color: AuryelColors.textMuted,
                  ),
                ),
                const SizedBox(height: 20),
                if (_error)
                  Text(
                    'Tes proches sont momentanément indisponibles.',
                    style: AuryelText.body(color: AuryelColors.textSecondary),
                  )
                else if (items == null)
                  const Center(
                    child: CircularProgressIndicator(
                      color: AuryelColors.goldLight,
                    ),
                  )
                else ...[
                  for (final r in items)
                    _RelativeCard(
                      relative: r,
                      onCompat: () => _compat(r),
                      onTalk: () => _talk(r),
                      onInvite: () => _invite(r),
                      onDelete: () => _delete(r),
                    ),
                  const SizedBox(height: 12),
                  if (items.length < 10)
                    AuryelGoldButton(
                      key: const Key('relatives-add'),
                      label: 'Ajouter un proche',
                      onTap: _add,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RelativeCard extends StatelessWidget {
  const _RelativeCard({
    required this.relative,
    required this.onCompat,
    required this.onTalk,
    required this.onInvite,
    required this.onDelete,
  });

  final Relative relative;
  final VoidCallback onCompat, onTalk, onInvite, onDelete;

  @override
  Widget build(BuildContext context) {
    final sub = [
      if (relative.relation.isNotEmpty) relative.relation,
      if (relative.sign != null) relative.sign!,
    ].join(' · ');
    Widget action(String label, IconData icon, VoidCallback onTap) =>
        TextButton.icon(
          onPressed: onTap,
          icon: PhosphorIcon(icon, size: 16, color: AuryelColors.goldLight),
          label: Text(
            label,
            style: AuryelText.body(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 6),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      relative.name,
                      style: AuryelText.displaySerif(fontSize: 22),
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Retirer',
                onPressed: onDelete,
                icon: const PhosphorIcon(
                  PhosphorIconsLight.trash,
                  size: 18,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
          ),
          Wrap(
            children: [
              action('Compatibilité', PhosphorIconsLight.heart, onCompat),
              action('En parler', PhosphorIconsLight.chatCircle, onTalk),
              action('Inviter', PhosphorIconsLight.shareNetwork, onInvite),
            ],
          ),
        ],
      ),
    );
  }
}

class _NewRelative {
  const _NewRelative(this.name, this.relation, this.birthDate);
  final String name;
  final String relation;
  final DateTime? birthDate;
}

class _AddRelativeSheet extends StatefulWidget {
  const _AddRelativeSheet();

  @override
  State<_AddRelativeSheet> createState() => _AddRelativeSheetState();
}

class _AddRelativeSheetState extends State<_AddRelativeSheet> {
  final _name = TextEditingController();
  final _relation = TextEditingController();
  DateTime? _birth;

  @override
  void dispose() {
    _name.dispose();
    _relation.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Date de naissance',
    );
    if (d != null && mounted) setState(() => _birth = d);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration deco(String label) => InputDecoration(
      labelText: label,
      labelStyle: AuryelText.body(color: AuryelColors.textMuted),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AuryelColors.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AuryelColors.gold),
      ),
    );
    final canSave = _name.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
        decoration: const BoxDecoration(
          color: AuryelColors.backgroundMid,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ajouter un proche',
                style: AuryelText.displaySerif(
                  fontSize: 26,
                  color: AuryelColors.goldLight,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('relative-name'),
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                style: AuryelText.body(color: AuryelColors.textCream),
                decoration: deco('Prénom'),
                onChanged: (_) => setState(() {}),
              ),
              TextField(
                key: const Key('relative-relation'),
                controller: _relation,
                maxLength: 60,
                style: AuryelText.body(color: AuryelColors.textCream),
                decoration: deco('Lien (mon copain, ma mère, une amie…)'),
              ),
              TextButton.icon(
                onPressed: _pickDate,
                icon: const PhosphorIcon(
                  PhosphorIconsLight.calendarBlank,
                  size: 18,
                  color: AuryelColors.goldLight,
                ),
                label: Text(
                  _birth == null
                      ? 'Date de naissance (facultatif)'
                      : 'Date de naissance : ${_birth!.day.toString().padLeft(2, '0')}/'
                            '${_birth!.month.toString().padLeft(2, '0')}/'
                            '${_birth!.year}',
                  style: AuryelText.body(color: AuryelColors.goldLight),
                ),
              ),
              const SizedBox(height: 10),
              AuryelGoldButton(
                key: const Key('relative-save'),
                label: 'Enregistrer',
                enabled: canSave,
                onTap: () => Navigator.pop(
                  context,
                  _NewRelative(
                    _name.text.trim(),
                    _relation.text.trim(),
                    _birth,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
