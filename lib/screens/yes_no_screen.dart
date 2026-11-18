import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/streak_sync.dart';
import '../state/consultation_controller.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_share.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/tarot_card_back.dart';
import 'consultation_screen.dart';

/// Tirage Oui / Non (11/10/2026) : gratuit, sans IA. Une carte des 22
/// arcanes majeurs, une tendance (oui / non / pas encore), une phrase
/// d'éclairage et un conseil. Jamais une certitude.
/// 18/11/2026 (Nathanyel) : 3 questions par jour, plus de « Nouveau tirage »
/// (on ne retire pas la même question), un conseil pour chaque réponse,
/// oui comme non, et le bouton « Partager ».
enum YesNo { yes, no, notYet }

/// Tendance et éclairage de chaque arcane.
const Map<String, (YesNo, String)> kYesNoReadings = {
  'le_fou': (
    YesNo.notYet,
    'Le Fou invite à oser, mais sans précipitation : laisse la situation se préciser.',
  ),
  'le_bateleur': (
    YesNo.yes,
    'Le Bateleur penche pour oui : tu as les moyens d’agir, lance-toi.',
  ),
  'la_papesse': (
    YesNo.notYet,
    'La Papesse demande d’écouter ce qui n’est pas encore dit avant de trancher.',
  ),
  'l_imperatrice': (
    YesNo.yes,
    'L’Impératrice penche pour oui : ce projet a de quoi fleurir.',
  ),
  'l_empereur': (
    YesNo.yes,
    'L’Empereur penche pour oui, à condition de poser un cadre clair.',
  ),
  'le_pape': (
    YesNo.yes,
    'Le Pape penche pour oui : un conseil ou un soutien t’aidera.',
  ),
  'l_amoureux': (
    YesNo.yes,
    'L’Amoureux penche pour oui, si le choix vient vraiment du cœur.',
  ),
  'le_chariot': (
    YesNo.yes,
    'Le Chariot penche pour oui : avance, l’élan est de ton côté.',
  ),
  'la_justice': (
    YesNo.notYet,
    'La Justice demande de peser le pour et le contre avant de répondre.',
  ),
  'l_ermite': (
    YesNo.notYet,
    'L’Ermite conseille de prendre du recul : la réponse mûrit encore.',
  ),
  'la_roue_de_fortune': (
    YesNo.yes,
    'La Roue de Fortune penche pour oui : quelque chose est en train de tourner.',
  ),
  'la_force': (
    YesNo.yes,
    'La Force penche pour oui : tu as plus de ressources que tu ne le crois.',
  ),
  'le_pendu': (
    YesNo.notYet,
    'Le Pendu dit « pas maintenant » : ce temps d’attente a un sens.',
  ),
  'la_mort': (
    YesNo.no,
    'L’Arcane sans nom penche pour non : un cycle se termine pour laisser place à autre chose.',
  ),
  'temperance': (
    YesNo.notYet,
    'Tempérance invite à la patience et à la mesure avant de décider.',
  ),
  'le_diable': (
    YesNo.no,
    'Le Diable penche pour non : regarde ce qui te retient ou t’attache.',
  ),
  'la_maison_dieu': (
    YesNo.no,
    'La Maison Dieu penche pour non : ce qui est fragile risque de se fissurer.',
  ),
  'l_etoile': (
    YesNo.yes,
    'L’Étoile penche pour oui : l’espoir est permis, garde le cap.',
  ),
  'la_lune': (
    YesNo.no,
    'La Lune penche pour non pour l’instant : tout n’est pas encore clair.',
  ),
  'le_soleil': (
    YesNo.yes,
    'Le Soleil penche franchement pour oui : la lumière est avec toi.',
  ),
  'le_jugement': (
    YesNo.yes,
    'Le Jugement penche pour oui : un renouveau se prépare.',
  ),
  'le_monde': (
    YesNo.yes,
    'Le Monde penche pour oui : quelque chose s’accomplit.',
  ),
};

/// Conseil de chaque arcane (18/11/2026) : une action simple, qui donne
/// envie de revenir. Jamais une certitude, jamais une prédiction.
const Map<String, String> kYesNoConseils = {
  'le_fou':
      'Note ce qui te tente vraiment, puis repose ta question demain : '
      'elle sera plus claire.',
  'le_bateleur':
      'Fais un premier pas concret aujourd’hui, même petit, et '
      'observe ce qui bouge.',
  'la_papesse':
      'Écoute avant de parler : observe ce qui se passe cette '
      'semaine, puis repose ta question.',
  'l_imperatrice':
      'Donne un peu d’attention à ce projet chaque jour : c’est '
      'ce soin qui le fera grandir.',
  'l_empereur':
      'Fixe-toi une règle simple et tiens-la : c’est elle qui '
      'donnera corps à ce oui.',
  'le_pape':
      'Demande l’avis d’une personne de confiance avant d’agir : sa '
      'parole t’aidera.',
  'l_amoureux':
      'Vérifie que ce choix te rend léger, pas seulement qu’il '
      'rassure les autres.',
  'le_chariot':
      'Choisis une date et avance : l’élan se perd si tu attends '
      'trop.',
  'la_justice':
      'Pose le pour et le contre sur papier, puis reviens demain '
      'avec ta question affinée.',
  'l_ermite':
      'Prends un moment au calme pour y voir clair : la réponse '
      'viendra de ce silence.',
  'la_roue_de_fortune':
      'Reste attentif aux prochains jours : une occasion '
      'peut arriver vite.',
  'la_force':
      'Garde ton calme et ta douceur : c’est ta patience qui fera '
      'pencher la balance.',
  'le_pendu':
      'Accepte d’attendre un peu : ce temps te montrera ce que tu ne '
      'vois pas encore.',
  'la_mort':
      'Laisse partir ce qui ne te nourrit plus : c’est la place libre '
      'qui fera venir le neuf.',
  'temperance':
      'Avance par petites étapes, sans forcer : l’équilibre '
      'reviendra.',
  'le_diable':
      'Repère ce qui te retient vraiment, puis repose ta question '
      'quand tu te sentiras plus libre.',
  'la_maison_dieu':
      'Ne t’accroche pas à ce qui vacille : protège-toi et '
      'repars sur des bases solides.',
  'l_etoile':
      'Garde confiance et fais un geste concret vers ce que tu '
      'espères.',
  'la_lune':
      'Ne décide rien sous le coup du doute : attends que les choses '
      's’éclaircissent.',
  'le_soleil':
      'Avance le cœur ouvert et partage cette belle énergie autour '
      'de toi.',
  'le_jugement':
      'Ose renouer ou recommencer : c’est le bon moment pour une '
      'seconde chance.',
  'le_monde': 'Savoure ce qui s’accomplit, puis fixe-toi un nouvel horizon.',
};

/// Questions Oui / Non par jour (18/11/2026).
const int kYesNoParJour = 3;

/// Compteur du jour, gardé sur le téléphone (date locale).
class YesNoQuota {
  YesNoQuota._();

  static const _cleJour = 'yesno_jour';
  static const _cleNombre = 'yesno_nombre';

  static String _jour(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Questions déjà posées aujourd'hui.
  static Future<int> faitesAujourdhui({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_cleJour) != _jour(now ?? DateTime.now())) return 0;
    return p.getInt(_cleNombre) ?? 0;
  }

  /// Ajoute une question et renvoie le total du jour.
  static Future<int> ajouter({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    final jour = _jour(now ?? DateTime.now());
    final n =
        (p.getString(_cleJour) == jour ? p.getInt(_cleNombre) ?? 0 : 0) + 1;
    await p.setString(_cleJour, jour);
    await p.setInt(_cleNombre, n);
    return n;
  }
}

String yesNoLabel(YesNo v) => switch (v) {
  YesNo.yes => 'OUI',
  YesNo.no => 'NON',
  YesNo.notYet => 'PAS ENCORE',
};

class YesNoScreen extends StatefulWidget {
  const YesNoScreen({super.key, this.random});

  /// Injectable pour les tests.
  final math.Random? random;

  @override
  State<YesNoScreen> createState() => _YesNoScreenState();
}

class _YesNoScreenState extends State<YesNoScreen> {
  final _question = TextEditingController();
  late final math.Random _rng = widget.random ?? math.Random();
  TarotArcana? _card;

  /// Questions déjà posées aujourd'hui (`null` tant que non lu).
  int? _faites;

  /// Premium : questions Oui / Non sans limite (18/11/2026).
  bool get _premium =>
      ConsultationScope.maybeOf(context)?.quota?.isPremium ?? false;

  int get _restantes =>
      _premium ? kYesNoParJour : kYesNoParJour - (_faites ?? 0);

  @override
  void initState() {
    super.initState();
    YesNoQuota.faitesAujourdhui().then((n) {
      if (mounted) setState(() => _faites = n);
    });
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  void _draw() {
    // Une carte par question, 3 questions par jour.
    if (_card != null || _faites == null || _restantes <= 0) return;
    final deck = kTarotMajorArcana
        .where((a) => kYesNoReadings.containsKey(a.key))
        .toList();
    setState(() {
      _card = deck[_rng.nextInt(deck.length)];
      _faites = _faites! + 1;
    });
    unawaited(YesNoQuota.ajouter());
    // Série de jours : un tirage Oui / Non valide la journée.
    unawaited(StreakSync.instance.record(StreakAction.tirage));
  }

  void _autreQuestion() {
    if (_restantes <= 0) return;
    setState(() {
      _card = null;
      _question.clear();
    });
  }

  ExplorerShareContent _partage(TarotArcana card, (YesNo, String) reading) {
    final q = _question.text.trim();
    return ExplorerShareContent(
      experienceType: 'oui_non',
      label: 'OUI / NON · ${card.name.toUpperCase()}',
      phrase: ExplorerShareContent.shorten(
        q.isEmpty
            ? '${yesNoLabel(reading.$1)}. ${reading.$2}'
            : '$q ${yesNoLabel(reading.$1)}.',
      ),
      invitation: 'Et toi, pose ta question à Auryel.',
    );
  }

  void _talk() {
    final card = _card;
    if (card == null) return;
    final reading = kYesNoReadings[card.key]!;
    final q = _question.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConsultationScreen(
          showBack: true,
          pendingContext:
              '${q.isEmpty ? 'J’ai fait un tirage Oui / Non' : 'Ma question : « $q »'}. '
              'J’ai tiré ${card.name} (${yesNoLabel(reading.$1).toLowerCase()}). '
              'Tu en penses quoi ?',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final reading = card == null ? null : kYesNoReadings[card.key];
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
                  'AURYEL · TIRAGE OUI / NON',
                  style: AuryelText.overline(color: AuryelColors.goldLight)
                      .copyWith(fontSize: 10, letterSpacing: 2.6),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pose ta question',
                  style: AuryelText.displaySerif(fontSize: 34, height: 1.05),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('yesno-question'),
                  controller: _question,
                  maxLength: 140,
                  style: AuryelText.body(color: AuryelColors.textCream),
                  decoration: InputDecoration(
                    hintText: 'Par exemple : va-t-il me recontacter ?',
                    hintStyle: AuryelText.body(color: AuryelColors.textMuted),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AuryelColors.glassBorder,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AuryelColors.gold),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: GestureDetector(
                    key: const Key('yesno-deck'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _draw,
                    child: SizedBox(
                      width: 170,
                      height: 260,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 450),
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: Tween(begin: 0.85, end: 1.0).animate(anim),
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: card == null
                            ? const TarotCardBack(key: ValueKey('back'))
                            : Image.asset(
                                card.assetPath,
                                key: ValueKey(card.key),
                                fit: BoxFit.contain,
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (reading == null && _faites != null && _restantes <= 0)
                  Text(
                    'Tu as posé tes $kYesNoParJour questions du jour. Reviens '
                    'demain pour $kYesNoParJour nouvelles questions.',
                    key: const Key('yesno-fini'),
                    textAlign: TextAlign.center,
                    style: AuryelText.body(color: AuryelColors.textSecondary),
                  )
                else if (reading == null)
                  Text(
                    'Concentre-toi sur ta question, puis touche la carte.',
                    textAlign: TextAlign.center,
                    style: AuryelText.body(color: AuryelColors.textMuted),
                  )
                else ...[
                  Text(
                    yesNoLabel(reading.$1),
                    key: const Key('yesno-answer'),
                    textAlign: TextAlign.center,
                    style: AuryelText.displaySerif(
                      fontSize: 40,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    reading.$2,
                    textAlign: TextAlign.center,
                    style: AuryelText.body(
                      fontSize: 14.5,
                      height: 1.5,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    key: const Key('yesno-conseil'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    decoration: BoxDecoration(
                      color: AuryelColors.glassSurface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AuryelColors.hairlineGold),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CONSEIL',
                          style: AuryelText.overline(
                            color: AuryelColors.goldLight,
                          ).copyWith(fontSize: 10, letterSpacing: 2.2),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          kYesNoConseils[card!.key] ?? '',
                          style: AuryelText.body(
                            fontSize: 14.5,
                            height: 1.5,
                            color: AuryelColors.textCream,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  BoutonPartagerResultat(content: _partage(card, reading)),
                  const SizedBox(height: 10),
                  AuryelGoldButton(
                    key: const Key('yesno-talk'),
                    label: 'En parler à mon guide',
                    onTap: _talk,
                  ),
                  const SizedBox(height: 4),
                  if (_restantes > 0)
                    TextButton(
                      key: const Key('yesno-autre'),
                      onPressed: _autreQuestion,
                      child: Text(
                        _premium
                            ? 'Poser une autre question'
                            : _restantes == 1
                            ? 'Poser une autre question (1 restante)'
                            : 'Poser une autre question '
                                  '($_restantes restantes)',
                        style: AuryelText.body(color: AuryelColors.goldLight),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'C’était ta dernière question du jour. Reviens '
                        'demain : $kYesNoParJour nouvelles questions '
                        't’attendent.',
                        key: const Key('yesno-dernier'),
                        textAlign: TextAlign.center,
                        style: AuryelText.body(
                          fontSize: 13.5,
                          color: AuryelColors.textSecondary,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Un éclairage symbolique pour réfléchir, jamais une certitude.',
                  textAlign: TextAlign.center,
                  style: AuryelText.body(
                    fontSize: 11.5,
                    color: AuryelColors.textMuted,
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
