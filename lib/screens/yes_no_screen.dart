import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/streak_sync.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/tarot_card_back.dart';
import 'consultation_screen.dart';

/// Tirage Oui / Non (11/10/2026) : gratuit, illimité, sans IA ni compteur.
/// Une carte des 22 arcanes majeurs, une tendance (oui / non / pas encore)
/// et une phrase d'éclairage. Jamais une certitude.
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

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  void _draw() {
    final deck = kTarotMajorArcana
        .where((a) => kYesNoReadings.containsKey(a.key))
        .toList();
    setState(() => _card = deck[_rng.nextInt(deck.length)]);
    // Série de jours : un tirage Oui / Non valide la journée.
    unawaited(StreakSync.instance.record(StreakAction.tirage));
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
                if (reading == null)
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
                  const SizedBox(height: 18),
                  AuryelGoldButton(
                    key: const Key('yesno-talk'),
                    label: 'En parler à mon guide',
                    onTap: _talk,
                  ),
                  TextButton(
                    onPressed: _draw,
                    child: Text(
                      'Nouveau tirage',
                      style: AuryelText.body(color: AuryelColors.goldLight),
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
