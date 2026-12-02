import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/streak_sync.dart';
import '../state/consultation_controller.dart';
import '../data/tarot_deck.dart';
import '../data/tirages_du_jour.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_share.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/tarot_card_back.dart';
import 'consultation_screen.dart';
import '../config/app_mode.dart';
import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../state/auth_controller.dart';

import '../data/heure_paris.dart';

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

/// Ce que dit chaque arcane et le conseil qui va avec (18/11/2026, revu à la
/// demande de Nathanyel : plus explicite, plus développé). Jamais une
/// certitude, jamais une prédiction ; la suite se développe avec le guide.
const Map<String, (String, String)> kYesNoConseils = {
  'le_fou': (
    'Le Fou est la carte des départs et de l’élan sans filet. Il montre une '
        'vraie envie d’avancer, mais aussi le risque de partir sans savoir où '
        'l’on va.',
    'Avant de foncer, prends le temps de nommer ce que tu attends vraiment de '
        'cette situation. Un pas réfléchi vaudra mieux qu’un saut dans le vide.',
  ),
  'le_bateleur': (
    'Le Bateleur est la carte des commencements et du savoir-faire. Tout est '
        'sur la table : tu as déjà les outils pour agir.',
    'Fais un premier geste concret dans les jours qui viennent, même modeste. '
        'C’est en commençant que la situation va se mettre en mouvement.',
  ),
  'la_papesse': (
    'La Papesse garde ses secrets : elle parle de ce qui mûrit en silence et '
        'de ce qui n’a pas encore été dit.',
    'Observe plus que tu n’agis pour l’instant. Écoute ton intuition et les '
        'petits signes : les réponses arrivent souvent quand on cesse de forcer.',
  ),
  'l_imperatrice': (
    'L’Impératrice est la carte de la séduction, de la créativité et de ce '
        'qui grandit. Ce que tu portes a de quoi s’épanouir.',
    'Mets en avant ce que tu as de plus lumineux et prends soin de ton projet '
        'ou de ta relation au quotidien. C’est cette attention qui fera la '
        'différence.',
  ),
  'l_empereur': (
    'L’Empereur représente la stabilité et la construction. Il penche pour '
        'oui, à condition de poser des bases solides.',
    'Clarifie ce que tu veux et donne-toi un cadre : une date, une limite, '
        'une décision. La solidité de ce oui dépend de la structure que tu lui '
        'donnes.',
  ),
  'le_pape': (
    'Le Pape est la carte du conseil, de la transmission et des engagements '
        'sincères. Il annonce un soutien sur ton chemin.',
    'N’hésite pas à demander l’avis d’une personne de confiance. Tu n’as pas à '
        'porter cette décision seul : une parole extérieure t’aidera à avancer.',
  ),
  'l_amoureux': (
    'L’Amoureux est la carte des choix du cœur. Il penche pour oui, mais te '
        'demande d’être au clair avec tes vraies envies.',
    'Vérifie que ce choix te ressemble vraiment, et pas seulement qu’il '
        'rassure les autres. Si ton cœur est léger en y pensant, c’est le bon '
        'chemin.',
  ),
  'le_chariot': (
    'Le Chariot est la carte de la victoire et du mouvement. L’élan est de '
        'ton côté et les choses peuvent avancer vite.',
    'Prends les rênes : décide d’une action et fixe-toi une échéance. Trop '
        'attendre pourrait faire retomber cette belle énergie.',
  ),
  'la_justice': (
    'La Justice pèse et équilibre. Elle ne tranche pas tant que tout n’a pas '
        'été posé sur la balance.',
    'Liste honnêtement le pour et le contre, et regarde les faits plus que '
        'les espoirs. La réponse apparaîtra quand la situation sera équilibrée.',
  ),
  'l_ermite': (
    'L’Ermite avance lentement, sa lanterne à la main. Il parle de recul, de '
        'patience et de sagesse intérieure.',
    'Accorde-toi un moment de calme pour faire le point, loin de l’agitation. '
        'Ce que tu cherches à savoir demande un peu de temps pour s’éclairer.',
  ),
  'la_roue_de_fortune': (
    'La Roue de Fortune annonce un changement de cycle. Quelque chose est en '
        'train de tourner en ta faveur.',
    'Reste ouvert aux occasions des prochains jours, même inattendues. Quand '
        'la roue tourne, il faut être prêt à saisir le moment.',
  ),
  'la_force': (
    'La Force est la carte du courage tranquille et de la maîtrise de soi. '
        'Elle dit oui à ceux qui restent doux et déterminés.',
    'Garde ton calme, même si la situation te bouscule. C’est par ta patience '
        'et ta douceur que tu obtiendras ce que tu souhaites.',
  ),
  'le_pendu': (
    'Le Pendu voit le monde à l’envers : il parle d’attente, de blocage '
        'passager et de changement de regard.',
    'Plutôt que de forcer, regarde la situation sous un autre angle. Ce temps '
        'd’arrêt a un sens : il prépare la suite.',
  ),
  'la_mort': (
    'L’Arcane sans nom n’annonce pas une fin brutale : il parle de '
        'transformation. Quelque chose doit se terminer pour laisser place au '
        'neuf.',
    'Demande-toi ce que tu dois laisser partir dans cette situation. Faire de '
        'la place est souvent le premier pas vers une réponse plus heureuse.',
  ),
  'temperance': (
    'Tempérance est la carte de l’équilibre et de l’apaisement. Elle invite à '
        'doser, à concilier, à ne rien précipiter.',
    'Avance par petites étapes et cherche le compromis plutôt que le tout ou '
        'rien. L’harmonie que tu cherches se construit doucement.',
  ),
  'le_diable': (
    'Le Diable parle d’attachements, de tentations et de liens qui '
        'enferment. Il penche pour non tant que quelque chose te retient.',
    'Repère ce qui te tient vraiment : une peur, une habitude, une personne. '
        'Tant que tu n’en es pas libéré, mieux vaut ne pas t’engager davantage.',
  ),
  'la_maison_dieu': (
    'La Maison Dieu annonce un ébranlement : ce qui est fragile risque de '
        'tomber pour mieux être rebâti.',
    'Ne t’accroche pas à ce qui vacille et protège-toi. Une remise en '
        'question aujourd’hui peut t’éviter une déception plus grande demain.',
  ),
  'l_etoile': (
    'L’Étoile est la carte de l’espoir et de la confiance retrouvée. Elle '
        'éclaire ta situation d’une lumière bienveillante.',
    'Garde confiance et fais un geste concret vers ce que tu espères. Les '
        'choses s’arrangent souvent quand on ose y croire et agir.',
  ),
  'la_lune': (
    'La Lune brouille les pistes : elle parle de doutes, d’émotions fortes et '
        'de ce qui n’est pas encore clair.',
    'Ne prends pas de décision importante sous le coup de l’inquiétude. '
        'Attends d’avoir des éléments concrets avant de t’engager.',
  ),
  'le_soleil': (
    'Le Soleil est la carte la plus lumineuse du jeu : réussite, joie, '
        'relations sincères. Il penche franchement pour oui.',
    'Avance avec confiance et le cœur ouvert. C’est le moment de partager ce '
        'que tu ressens et de profiter de cette belle énergie.',
  ),
  'le_jugement': (
    'Le Jugement annonce un réveil, une nouvelle chance, parfois un retour. '
        'Quelque chose se libère.',
    'Ose renouer, recommencer ou dire ce que tu n’as jamais osé dire. Cette '
        'carte t’encourage à répondre à l’appel.',
  ),
  'le_monde': (
    'Le Monde est la carte de l’accomplissement : un cycle se termine bien, '
        'tu touches au but.',
    'Savoure ce qui se réalise et reconnais le chemin parcouru. Puis fixe-toi '
        'un nouvel horizon pour continuer d’avancer.',
  ),
};

/// Dernière phrase du conseil : on développe avec son guide (Nathanyel,
/// 18/11/2026), jamais « reviens demain ».
String yesNoInvitationGuide(YesNo v) => switch (v) {
  YesNo.yes => coachText(
    'Pour savoir comment faire de ce oui une réalité, développe ta question '
    'avec ton guide.',
  ),
  YesNo.no => coachText(
    'Pour comprendre ce qui bloque et ce que tu peux faire, développe ta '
    'question avec ton guide.',
  ),
  YesNo.notYet => coachText(
    'Pour savoir quand et comment avancer, développe ta question avec ton '
    'guide.',
  ),
};

/// Questions Oui / Non par jour (22/11/2026 : 1, répondue par le guide,
/// gratuit comme Premium).
const int kYesNoParJour = 1;

/// Compteur du jour, gardé sur le téléphone (date locale).
class YesNoQuota {
  YesNoQuota._();

  static const _cleJour = 'yesno_jour';
  static const _cleNombre = 'yesno_nombre';

  static String _jour(DateTime d) => jourParis(d);

  /// Questions déjà posées aujourd'hui.
  static Future<int> faitesAujourdhui({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_cleJour) != _jour(now ?? DateTime.now())) return 0;
    return p.getInt(_cleNombre) ?? 0;
  }

  static const _cleVerdict = 'yesno_verdict';

  /// Réponse du jour (`oui`, `non`, `pas_encore`), ou `null` si aucune
  /// question n'a été posée aujourd'hui : la tuile de l'Accueil l'affiche.
  static Future<String?> verdictDuJour({DateTime? now}) async {
    final p = await SharedPreferences.getInstance();
    final v = p.getString(_cleVerdict);
    final jour = _jour(now ?? DateTime.now());
    if (v == null || !v.startsWith('$jour|')) return null;
    final verdict = v.substring(jour.length + 1);
    return verdict.isEmpty ? null : verdict;
  }

  /// Ajoute une question et renvoie le total du jour.
  static Future<int> ajouter({DateTime? now, String? verdict}) async {
    final p = await SharedPreferences.getInstance();
    final jour = _jour(now ?? DateTime.now());
    if (verdict != null && verdict.isNotEmpty) {
      await p.setString(_cleVerdict, '$jour|$verdict');
    }
    final n =
        (p.getString(_cleJour) == jour ? p.getInt(_cleNombre) ?? 0 : 0) + 1;
    await p.setString(_cleJour, jour);
    await p.setInt(_cleNombre, n);
    TiragesDuJour.signaler();
    return n;
  }
}

String yesNoLabel(YesNo v) => switch (v) {
  YesNo.yes => 'OUI',
  YesNo.no => 'NON',
  YesNo.notYet => 'PAS ENCORE',
};

class YesNoScreen extends StatefulWidget {
  const YesNoScreen({super.key, this.random, this.carteInitiale});

  /// Carte tirée sur la page web (18/11/2026) : la réponse s'affiche tout de
  /// suite, sans compter parmi les 3 questions du jour.
  final String? carteInitiale;

  /// Injectable pour les tests.
  final math.Random? random;

  @override
  State<YesNoScreen> createState() => _YesNoScreenState();
}

class _YesNoScreenState extends State<YesNoScreen> {
  final _question = TextEditingController();
  TarotArcana? _card;

  /// Réponse du guide (22/11/2026) ; `null` : carte de la page web.
  OuiNonReponse? _reponse;
  bool _envoi = false;
  String? _erreur;

  /// Questions restantes données par le serveur (`null` : inconnu).
  int? _restantesServeur;
  bool _premiumServeur = false;

  /// Questions déjà posées aujourd'hui (`null` tant que non lu).
  int? _faites;

  bool get _premium =>
      _premiumServeur ||
      (ConsultationScope.maybeOf(context)?.quota?.isPremium ?? false);

  /// 22/11/2026 : 1 question par jour, gratuit comme Premium.
  int get _restantes => _restantesServeur ?? (kYesNoParJour - (_faites ?? 0));

  @override
  void initState() {
    super.initState();
    final initiale = widget.carteInitiale;
    if (initiale != null) {
      for (final a in kTarotMajorArcana) {
        if (a.key == initiale && kYesNoReadings.containsKey(a.key)) _card = a;
      }
    }
    YesNoQuota.faitesAujourdhui().then((n) {
      if (mounted) setState(() => _faites = n);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_chargerStatut());
    });
  }

  Future<void> _chargerStatut() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return;
      final st = await api.ouiNonStatut(token);
      if (!mounted) return;
      setState(() {
        _premiumServeur = st.premium;
        _restantesServeur = st.restantes;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  /// Tirage : le serveur tire la carte et le guide répond à LA question.
  Future<void> _draw() async {
    if (_card != null || _envoi || _faites == null || _restantes <= 0) return;
    final q = _question.text.trim();
    if (q.length < 3) {
      setState(() => _erreur = 'Écris d’abord ta question.');
      return;
    }
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) throw StateError('session');
      final r = await api.ouiNon(token, q);
      if (!mounted) return;
      TarotArcana? carte;
      for (final a in kTarotMajorArcana) {
        if (a.key == r.cardKey) carte = a;
      }
      setState(() {
        _envoi = false;
        _reponse = r;
        _card = carte;
        if (!r.sujetProtege) {
          _faites = (_faites ?? 0) + 1;
          _restantesServeur = r.restantes;
        }
      });
      if (!r.sujetProtege) {
        unawaited(YesNoQuota.ajouter(verdict: r.verdict));
        unawaited(StreakSync.instance.record(StreakAction.tirage));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _envoi = false;
        if (e.statusCode == 429) {
          _restantesServeur = 0;
          _erreur = null;
        } else {
          _erreur = 'La carte ne répond pas. Réessaie dans un instant.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _envoi = false;
        _erreur = 'Pas de connexion. Vérifie ton réseau et réessaie.';
      });
    }
  }

  void _autreQuestion() {
    if (_restantes <= 0) return;
    setState(() {
      _card = null;
      _reponse = null;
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

  YesNo? get _verdict {
    final r = _reponse;
    if (r != null) {
      return switch (r.verdict) {
        'oui' => YesNo.yes,
        'non' => YesNo.no,
        'pas_encore' => YesNo.notYet,
        _ => null,
      };
    }
    final card = _card;
    return card == null ? null : kYesNoReadings[card.key]?.$1;
  }

  String get _texteReponse =>
      _reponse?.texte ?? kYesNoReadings[_card?.key]?.$2 ?? '';

  void _talk() {
    final card = _card;
    final verdict = _verdict;
    if (card == null || verdict == null) return;
    final reading = (verdict, _texteReponse);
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
    final verdict = _verdict;
    final reading = card == null || verdict == null
        ? null
        : (verdict, _texteReponse);
    final protege = _reponse?.sujetProtege ?? false;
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
                    onTap: () => unawaited(_draw()),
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
                if (protege)
                  Text(
                    _reponse!.texte,
                    key: const Key('yesno-protege'),
                    textAlign: TextAlign.center,
                    style: AuryelText.body(color: AuryelColors.textSecondary),
                  )
                else if (_envoi)
                  Text(
                    coachText(
                      'Ta carte se retourne, ton guide lit ta question…',
                    ),
                    key: const Key('yesno-envoi'),
                    textAlign: TextAlign.center,
                    style: AuryelText.body(color: AuryelColors.textMuted),
                  )
                else if (reading == null && _erreur != null)
                  Text(
                    _erreur!,
                    key: const Key('yesno-erreur'),
                    textAlign: TextAlign.center,
                    style: AuryelText.body(color: AuryelColors.goldLight),
                  )
                else if (reading == null && _faites != null && _restantes <= 0)
                  Text(
                    'Tu as posé ta question du jour. Reviens demain pour une '
                    'nouvelle question.',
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
                  _BlocTexte(
                    cle: 'yesno-sens',
                    titre: 'CE QUE DIT LA CARTE',
                    texte: kYesNoConseils[card!.key]?.$1 ?? '',
                  ),
                  const SizedBox(height: 10),
                  _BlocTexte(
                    cle: 'yesno-conseil',
                    titre: _reponse != null
                        ? 'POUR ALLER PLUS LOIN'
                        : 'CONSEIL',
                    texte: _reponse != null
                        ? yesNoInvitationGuide(reading.$1)
                        : '${kYesNoConseils[card.key]?.$2 ?? ''}\n\n'
                              '${yesNoInvitationGuide(reading.$1)}',
                  ),
                  const SizedBox(height: 18),
                  BoutonPartagerResultat(content: _partage(card, reading)),
                  const SizedBox(height: 10),
                  AuryelGoldButton(
                    key: const Key('yesno-talk'),
                    label: coachText('En parler à mon guide'),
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
                        'C’était ta question du jour. Reviens demain pour une '
                        'nouvelle question.',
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

/// Bloc « Ce que dit la carte » / « Conseil » du Oui / Non.
class _BlocTexte extends StatelessWidget {
  const _BlocTexte({
    required this.cle,
    required this.titre,
    required this.texte,
  });

  final String cle;
  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(cle),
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
          titre,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.2),
        ),
        const SizedBox(height: 6),
        Text(
          texte,
          style: AuryelText.body(
            fontSize: 14.5,
            height: 1.5,
            color: AuryelColors.textCream,
          ),
        ),
      ],
    ),
  );
}
