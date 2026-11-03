import '../../analytics/journey.dart';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../analytics/first_party_analytics.dart';
import '../../data/ai_consent_store.dart';
import '../../data/birth_date_parser.dart';
import '../../data/gender_prefs.dart';
import '../../state/auryel_state.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/gender_choice.dart';
import '../../web/wa_arrival.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/onboarding_scaffold.dart';
import '../ai_consent_screen.dart';
import 'guide_assignment_entry_screen.dart';
import '../../widgets/birth_date_input_formatter.dart';

/// Parcours court (11/10/2026) — identité en UN écran : prénom + date de
/// naissance, puis accord IA, puis compte. Les anciens écrans « une personne
/// occupe tes pensées ? » (facultatif, désormais dans Profil > Mes proches) et
/// « Bienvenue dans Auryel » (purement informatif) ont été retirés.
///
/// RÈGLE 18+ (J2) : une date valide mais < 18 ans ([meetsMinimumAge] == false)
/// laisse « Continuer » désactivé, affiche [kMinimumAgeMessage] et n'écrit
/// rien dans l'état : l'onboarding ne peut pas continuer. [AdultGate] et le
/// serveur restent les garde-fous suivants.
class FirstNameScreen extends StatefulWidget {
  const FirstNameScreen({super.key});

  @override
  State<FirstNameScreen> createState() => _FirstNameScreenState();
}

class _FirstNameScreenState extends State<FirstNameScreen> {
  @override
  void initState() {
    super.initState();
    Journey.step('prenom_whatsapp', 24);
  }

  final _nameCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _dateFocus = FocusNode();
  DateTime? _parsed;
  bool _prefilled = false;
  bool _busy = false;
  String? _genre;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    // Préremplissage (retour arrière, reprise d'onboarding) : jamais de vide.
    final state = AuryelStateScope.of(context);
    final name = state.firstName;
    if (name != null && name.trim().isNotEmpty) _nameCtrl.text = name;
    final birth = state.birthDate;
    if (birth != null) {
      _dateCtrl.text = formatBirthDateFr(birth);
      _parsed = parseBirthDate(_dateCtrl.text);
    }
    // Accueil WhatsApp : prénom donné dans la conversation.
    final waName = WaArrival.invite.value?.firstName;
    if (waName != null && _nameCtrl.text.trim().isEmpty) {
      _nameCtrl.text = waName;
    }
    WaArrival.invite.addListener(_applyWaInvite);
    GenderPrefs.load().then((v) {
      if (mounted && v != null && _genre == null) setState(() => _genre = v);
    });
  }

  void _applyWaInvite() {
    final name = WaArrival.invite.value?.firstName;
    if (!mounted || name == null || _nameCtrl.text.trim().isNotEmpty) {
      if (mounted) setState(() {});
      return;
    }
    setState(() => _nameCtrl.text = name);
  }

  @override
  void dispose() {
    WaArrival.invite.removeListener(_applyWaInvite);
    _nameCtrl.dispose();
    _dateCtrl.dispose();
    _dateFocus.dispose();
    super.dispose();
  }

  bool get _tooYoung => _parsed != null && !meetsMinimumAge(_parsed!);

  bool get _valid =>
      _nameCtrl.text.trim().isNotEmpty && _parsed != null && !_tooYoung;

  Future<void> _pickFromCalendar() async {
    final now = DateTime.now();
    final result = await showDatePicker(
      context: context,
      initialDate: _parsed ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'DATE DE NAISSANCE',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: ColorScheme.dark(
            primary: AuryelColors.gold,
            onPrimary: AuryelColors.backgroundDeep,
            surface: AuryelColors.surface,
            onSurface: AuryelColors.textCream,
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: AuryelColors.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (result == null) return;
    _dateCtrl.text = formatBirthDateFr(result);
    setState(() => _parsed = parseBirthDate(_dateCtrl.text));
  }

  Future<void> _continue() async {
    final name = _nameCtrl.text.trim();
    final date = _parsed;
    // Refus propre : rien n'est écrit, aucune navigation.
    if (_busy || name.isEmpty || date == null || !meetsMinimumAge(date)) {
      return;
    }
    _busy = true;
    FocusScope.of(context).unfocus();
    final state = AuryelStateScope.of(context);
    final analytics = FirstPartyAnalyticsScope.maybeReadOf(context);
    await state.setFirstName(name);
    await state.setBirthDate(date);
    if (_genre != null) await GenderPrefs.save(_genre!);
    await state.setOnboardingStep('assignment');
    analytics?.log('identity_completed');
    // Accord IA (Apple 5.1.2(i)) AVANT l'attribution du guide et toute
    // consultation : rien n'a encore été envoyé à l'IA ici.
    final consented = await AiConsentStore.hasConsented();
    _busy = false;
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (consented) {
      navigator.push(
        MaterialPageRoute(builder: (_) => const GuideAssignmentEntryScreen()),
      );
      return;
    }
    navigator.push(
      MaterialPageRoute(
        builder: (_) => AiConsentScreen(
          onAccepted: () => navigator.pushReplacement(
            MaterialPageRoute(
              builder: (_) => const GuideAssignmentEntryScreen(),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: AuryelText.display(
      fontSize: 22,
      fontWeight: FontWeight.w500,
      color: AuryelColors.textMuted,
    ),
    enabledBorder: UnderlineInputBorder(
      borderSide: BorderSide(color: AuryelColors.warmBorder),
    ),
    focusedBorder: const UnderlineInputBorder(
      borderSide: BorderSide(color: AuryelColors.gold, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rawDate = _dateCtrl.text.trim();
    final showDateError = rawDate.isNotEmpty && _parsed == null;
    final fieldStyle = AuryelText.display(
      fontSize: 22,
      fontWeight: FontWeight.w500,
    );

    return OnboardingScaffold(
      step: 1,
      totalSteps: 2,
      showBack: false,
      title: 'Comment veux-tu qu’on t’appelle ?',
      subtitle: 'Ton prénom et ta date de naissance suffisent à ton guide.',
      ctaLabel: 'Continuer',
      ctaEnabled: _valid,
      onCta: _continue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WaInviteBanner(invite: WaArrival.invite.value),
          TextField(
            key: const Key('identity-first-name'),
            controller: _nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            style: fieldStyle,
            cursorColor: AuryelColors.gold,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _dateFocus.requestFocus(),
            decoration: _decoration('Ton prénom'),
          ),
          const SizedBox(height: 26),
          Text(
            'Ta date de naissance',
            style: AuryelText.body(
              fontSize: 13,
              color: AuryelColors.textSecondary,
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('identity-birth-date'),
                  controller: _dateCtrl,
                  focusNode: _dateFocus,
                  keyboardType: TextInputType.datetime,
                  inputFormatters: const [BirthDateInputFormatter()],
                  textInputAction: TextInputAction.done,
                  style: fieldStyle,
                  cursorColor: AuryelColors.gold,
                  onChanged: (v) => setState(() => _parsed = parseBirthDate(v)),
                  onSubmitted: (_) => _continue(),
                  decoration: _decoration('jj/mm/aaaa'),
                ),
              ),
              // Option secondaire — jamais obligatoire.
              IconButton(
                tooltip: 'Choisir dans le calendrier',
                onPressed: _pickFromCalendar,
                icon: PhosphorIcon(
                  PhosphorIconsThin.calendarBlank,
                  size: 22,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _dateStatus(showDateError),
          const SizedBox(height: 26),
          Text(
            'Tu es',
            style: AuryelText.body(
              fontSize: 13,
              color: AuryelColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          GenderChoice(
            value: _genre,
            onChanged: (v) => setState(() => _genre = v),
          ),
          const SizedBox(height: 6),
          Text(
            'Pour que ton guide te parle au bon accord.',
            style: AuryelText.body(fontSize: 12, color: AuryelColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _dateStatus(bool showDateError) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_tooYoung)
          Text(
            kMinimumAgeMessage,
            style: AuryelText.body(
              fontSize: 13,
              height: 1.4,
              color: AuryelColors.textSecondary,
            ),
          )
        else if (_parsed != null)
          Text(
            '${formatBirthDateFr(_parsed!)} ✓',
            style: AuryelText.body(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          )
        else if (showDateError)
          Text(
            'Vérifie ta date de naissance',
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
          ),
      ],
    );
  }
}

/// « Séléna t'attend, Léa » : arrivée par l'accueil WhatsApp, guide imposé.
class WaInviteBanner extends StatelessWidget {
  const WaInviteBanner({super.key, required this.invite});

  final WaInvite? invite;

  @override
  Widget build(BuildContext context) {
    final inv = invite;
    final advisor = inv == null ? null : advisorByGuideKey(inv.guideKey);
    if (inv == null || advisor == null) return const SizedBox.shrink();
    final name = inv.firstName;
    final text = name == null
        ? '${advisor.name} t’attend'
        : '${advisor.name} t’attend, $name';
    return Container(
      key: const Key('wa-invite-banner'),
      margin: const EdgeInsets.only(bottom: 22),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Row(
        children: [
          ClipOval(
            child: Image.asset(
              advisor.assetPath,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(width: 52, height: 52),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: AuryelText.displaySerif(
                fontSize: 21,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
