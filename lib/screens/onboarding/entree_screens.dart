// Entrée en 4 écrans (10/11/2026, plan 90 jours étape 4, maquette validée
// `maquettes/refonte-2026-11-10/planche.png`, écrans 1 à 4) :
//   1. Ta question : sujet + question libre + prénom facultatif ;
//   2. Ton guide : guide recommandé pour le sujet, modifiable ;
//   3. Ce qu'il faut savoir : IA, transmission, divertissement, case 18 ans ;
//   4. Crée ton espace (11/11/2026, décision de Nathanyel : compte
//      OBLIGATOIRE, sans quitter l'appli) : Google en un appui, ou e-mail +
//      mot de passe (aucun code à la création) ; « J'ai déjà un compte » ;
//   5. la discussion s'ouvre : la question de l'écran 1 part toute seule et
//      la 1re bulle est la réponse du guide.
// La saisie est gardée en brouillon (téléphone) : si l'appli est fermée en
// route, la question n'est pas à retaper.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../analytics/first_party_analytics.dart';
import '../../api/api_client.dart';
import '../../api/lecture_api.dart';
import '../../data/accueil_jeux.dart';
import '../../config/legal_texts.dart';
import '../../state/consultation_controller.dart';
import '../../state/post_login.dart';
import '../../widgets/auth_fields.dart';
import '../../widgets/google_sign_in_button.dart';
import '../../data/ai_consent_store.dart';
import '../../data/invitation_auto.dart';
import '../../data/partner_link_auto.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../web/pending_question_store.dart';
import '../../widgets/advisors_carousel.dart';
import '../../widgets/gold_button.dart';
import '../../widgets/main_nav_shell.dart';
import '../../widgets/premium_decor.dart';
import '../advisor_chooser_screen.dart';
import '../ai_consent_screen.dart';
import '../chat_screen.dart';
import '../legal_document_screen.dart';
import 'email_auth_screen.dart';
import '../../config/app_mode.dart';

/// Un sujet de l'écran 1 et le guide qu'il recommande.
class EntreeSujet {
  const EntreeSujet(this.id, this._label, this.guideKey, [this._labelIphone]);
  final String id;
  final String _label;
  final String guideKey;

  /// Libellé propre à l'iPhone (sans « avenir », règle Apple 4.3(b)).
  final String? _labelIphone;
  String get label => modeReflexion ? (_labelIphone ?? _label) : _label;
}

const List<EntreeSujet> kEntreeSujets = [
  EntreeSujet('amour', 'Amour', 'selena'),
  EntreeSujet('ex', 'Un ex', 'luna'),
  EntreeSujet('travail', 'Travail', 'maia'),
  EntreeSujet('argent', 'Argent', 'maia'),
  EntreeSujet('famille', 'Famille', 'raphael'),
  EntreeSujet('decision', 'Une décision', 'orion'),
];

/// Les 3 thèmes proposés après les jeux d'accueil (cahier du 16/11/2026),
/// chacun avec son guide : amour = Séléna, avenir = Myriam (tarot, lien avec
/// la carte révélée), une personne = Cassandre. Le guide reste modifiable.
const List<EntreeSujet> kEntreeThemes = [
  EntreeSujet('theme_amour', 'Amour et relations', 'selena'),
  EntreeSujet('theme_avenir', 'Mon avenir', 'myriam', 'Mes projets'),
  EntreeSujet('theme_personne', 'Une personne en particulier', 'cassandre'),
];

/// Ce que la personne a saisi, transmis d'écran en écran.
class EntreeSaisie {
  const EntreeSaisie({
    required this.sujet,
    required this.question,
    this.prenom = '',
    this.guideKey,
  });
  final EntreeSujet sujet;
  final String question;
  final String prenom;
  final String? guideKey;

  EntreeSaisie avecGuide(String key) => EntreeSaisie(
    sujet: sujet,
    question: question,
    prenom: prenom,
    guideKey: key,
  );
}

/// Brouillon de l'entrée, gardé sur le téléphone jusqu'à l'envoi de la
/// question (appli fermée pendant la création du compte : rien à retaper).
class EntreeBrouillon {
  static const _cle = 'entree_brouillon_v1';

  static Future<void> garder(EntreeSaisie s) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cle,
        jsonEncode({
          'sujet': s.sujet.id,
          'question': s.question,
          'prenom': s.prenom,
          'guide': ?s.guideKey,
        }),
      );
    } on Object {
      // Brouillon facultatif : jamais bloquant.
    }
  }

  static Future<EntreeSaisie?> lire() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(_cle);
      if (brut == null) return null;
      final j = jsonDecode(brut) as Map<String, dynamic>;
      final sujet = [...kEntreeSujets, ...kEntreeThemes].firstWhere(
        (x) => x.id == j['sujet'],
        orElse: () => kEntreeSujets.first,
      );
      final question = (j['question'] ?? '').toString();
      if (question.isEmpty) return null;
      return EntreeSaisie(
        sujet: sujet,
        question: question,
        prenom: (j['prenom'] ?? '').toString(),
        guideKey: j['guide'] as String?,
      );
    } on Object {
      return null;
    }
  }

  static Future<void> effacer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_cle);
    } on Object {
      // rien
    }
  }
}

// ---------------------------------------------------------------------------
// Habillage commun (fond étoilé, barre d'étapes, sur-titre, titre serif)
// ---------------------------------------------------------------------------

class _EntreePage extends StatelessWidget {
  const _EntreePage({
    required this.etape,
    required this.surTitre,
    required this.child,
    required this.bas,
    this.titre,
    this.surTitreCentre = false,
  });

  final int etape;
  final String surTitre;
  final String? titre;
  final bool surTitreCentre;
  final Widget child;
  final Widget bas;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AuryelColors.backgroundDeep,
    resizeToAvoidBottomInset: true,
    body: Stack(
      children: [
        const Positioned.fill(child: NightSkyBackground()),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Etapes(etape: etape),
                const SizedBox(height: 18),
                Text(
                  surTitre,
                  textAlign: surTitreCentre
                      ? TextAlign.center
                      : TextAlign.start,
                  style: AuryelText.overline(color: AuryelColors.gold),
                ),
                if (titre != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    titre!,
                    style: AuryelText.displaySerif(fontSize: 32, height: 1.12),
                  ),
                ],
                const SizedBox(height: 18),
                Expanded(child: child),
                const SizedBox(height: 12),
                bas,
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Etapes extends StatelessWidget {
  const _Etapes({required this.etape});
  final int etape;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 1; i <= 4; i++)
        Container(
          width: 26,
          height: 3,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: i <= etape ? AuryelColors.gold : AuryelColors.glassBorder,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}

InputDecoration _champ(String indice) => InputDecoration(
  hintText: indice,
  hintStyle: AuryelText.bodySecondary(),
  filled: true,
  fillColor: AuryelColors.glassSurface,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AuryelColors.glassBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: AuryelColors.gold),
  ),
);

// ---------------------------------------------------------------------------
// Écran 1 — Ta question
// ---------------------------------------------------------------------------

class EntreeQuestionScreen extends StatefulWidget {
  const EntreeQuestionScreen({
    super.key,
    this.theme,
    this.questionInitiale,
    this.phraseGuide,
    this.reponsesRapides,
    this.lecture,
    this.attenteLecture = const Duration(seconds: 20),
  });

  /// Thème choisi après les jeux d'accueil : le sujet est déjà fixé.
  final EntreeSujet? theme;

  /// Question préremplie (prénom deviné au jeu : « Que se passe-t-il avec
  /// Lucie ? »). Modifiable.
  final String? questionInitiale;

  /// Après les jeux : la phrase que le guide « dit » déjà, au-dessus de la
  /// question (« Lucie… et La Lune. Ce n'est pas un hasard. … »).
  final String? phraseGuide;

  /// « Je cherche l'amour » (17/11/2026) : réponses en un appui
  /// (libellé, question envoyée au guide), la saisie libre reste possible.
  final List<(String, String)>? reponsesRapides;

  /// « Je cherche l'amour » (17/11/2026, idée de Nathanyel validée avec
  /// ChatGPT et DeepSeek) : le guide COMMENCE sa lecture ici, puis invite à
  /// créer son espace pour recevoir la suite. Sans lecture (serveur coupé,
  /// échec, attente trop longue) : l'écran habituel avec les questions.
  final LectureSuivi? lecture;

  /// Attente maximale de la lecture sur cet écran avant de revenir aux
  /// questions.
  final Duration attenteLecture;

  @override
  State<EntreeQuestionScreen> createState() => _EntreeQuestionScreenState();
}

class _EntreeQuestionScreenState extends State<EntreeQuestionScreen> {
  late EntreeSujet? _sujet = widget.theme;

  /// Thème des jeux (16/11/2026, avis ChatGPT + DeepSeek) : le guide et la
  /// question sur le MÊME écran, puis directement la suite (pas d'écran guide).
  late AdvisorInfo? _guide = widget.theme == null
      ? null
      : (advisorByGuideKey(widget.theme!.guideKey) ?? kAdvisors.first);
  String? _guideBrouillon;
  final _question = TextEditingController();
  final _prenom = TextEditingController();

  // Lecture commencée : phrases montrées une à une.
  Timer? _attente;
  Timer? _phrases;
  int _phrasesVues = 0;
  bool _lectureAbandonnee = false;

  // 17/11/2026 (Samsung 720 px) : l'encadré de la coupure restait sous le
  // bouton ; la page descend avec chaque phrase qui apparaît.
  final _defilement = ScrollController();

  void _suivreLecture() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_defilement.hasClients) return;
      unawaited(
        _defilement.animateTo(
          _defilement.position.maxScrollExtent,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  LectureEtat? get _etatLecture => widget.lecture?.etat;

  /// La lecture est (ou sera bientôt) affichée à la place des questions.
  bool get _modeLecture {
    final e = _etatLecture;
    if (widget.lecture == null || _lectureAbandonnee || e == null) return false;
    return e.statut == LectureStatut.enCours || e.statut == LectureStatut.pret;
  }

  bool get _lecturePrete =>
      _modeLecture && _etatLecture!.statut == LectureStatut.pret;

  List<String> get _phrasesLecture =>
      decouperPhrases(_etatLecture?.debut ?? '');

  void _surLecture() {
    if (!mounted) return;
    setState(() {});
    if (_lecturePrete) _montrerPhrases();
  }

  void _montrerPhrases() {
    _attente?.cancel();
    if (_phrases != null) return;
    final n = _phrasesLecture.length;
    setState(() => _phrasesVues = 1);
    _phrases = Timer.periodic(const Duration(milliseconds: 1100), (t) {
      if (!mounted || _phrasesVues > n) return t.cancel();
      setState(() => _phrasesVues++);
      _suivreLecture();
    });
  }

  @override
  void initState() {
    super.initState();
    final q = widget.questionInitiale;
    if (q != null && q.isNotEmpty) _question.text = q;
    _question.addListener(() => setState(() {}));
    final lecture = widget.lecture;
    if (lecture != null) {
      lecture.ecouter(_surLecture);
      final rapides = widget.reponsesRapides ?? const [];
      if (rapides.isNotEmpty) _question.text = rapides.first.$2;
      if (_lecturePrete) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _montrerPhrases());
      } else {
        _attente = Timer(widget.attenteLecture, () {
          if (mounted && !_lecturePrete) {
            setState(() => _lectureAbandonnee = true);
          }
        });
      }
    }
    unawaited(_reprendreBrouillon());
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'onboarding_step',
        properties: const {'step': 'entree_question', 'index': 1},
      ),
    );
  }

  @override
  void dispose() {
    widget.lecture?.oublier(_surLecture);
    _attente?.cancel();
    _phrases?.cancel();
    _defilement.dispose();
    _question.dispose();
    _prenom.dispose();
    super.dispose();
  }

  Future<void> _reprendreBrouillon() async {
    final b = await EntreeBrouillon.lire();
    if (b == null || !mounted || _question.text.isNotEmpty) return;
    if (widget.theme != null && b.sujet.id != widget.theme!.id) return;
    setState(() {
      _sujet = b.sujet;
      _question.text = b.question;
      _prenom.text = b.prenom;
      _guideBrouillon = b.guideKey;
    });
  }

  bool get _pret => _sujet != null && _question.text.trim().length >= 3;

  void _continuer() {
    final sujet = _sujet;
    if (sujet == null || !_pret) return;
    // La personne a lu le début : le 1er message portera la lecture, et le
    // guide reprendra ce début mot pour mot.
    final idLecture = _lecturePrete ? _etatLecture?.id : null;
    if (idLecture != null) {
      unawaited(AccueilJeuxStore.ajouterLecture(idLecture));
    }
    final saisie = EntreeSaisie(
      sujet: sujet,
      question: _question.text.trim(),
      prenom: _prenom.text.trim(),
      // Guide choisi avant une fermeture de l'appli (même sujet seulement).
      guideKey: _guideBrouillon,
    );
    final guide = _guide;
    if (guide != null) {
      final avecGuide = saisie.avecGuide(guide.guideKey);
      unawaited(EntreeBrouillon.garder(avecGuide));
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => EntreeInfoScreen(saisie: avecGuide),
        ),
      );
      return;
    }
    unawaited(EntreeBrouillon.garder(saisie));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EntreeGuideScreen(saisie: saisie),
      ),
    );
  }

  Future<void> _autreGuide() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => AdvisorChooserScreen(
          currentName: _guide?.name,
          onPick: (a) {
            setState(() {
              // La lecture commencée est celle du guide proposé : avec un
              // autre guide, on revient aux questions.
              if (a.guideKey != _guide?.guideKey) _lectureAbandonnee = true;
              _guide = a;
            });
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  Widget _blocGuide(AdvisorInfo guide) => Column(
    children: [
      Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AuryelColors.gold, width: 1.5),
              image: DecorationImage(
                image: AssetImage(guide.assetPath),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(guide.name, style: AuryelText.displaySerif(fontSize: 28)),
                GestureDetector(
                  key: const Key('entree-autre-guide'),
                  onTap: _autreGuide,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      coachText('Choisir un autre guide'),
                      style: AuryelText.body(
                        fontSize: 13,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      if (!_modeLecture && (widget.phraseGuide ?? '').isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(
          '« ${widget.phraseGuide} »',
          key: const Key('entree-phrase-guide'),
          style: AuryelText.displaySerif(
            fontSize: 21,
            height: 1.3,
            color: AuryelColors.goldLight,
          ),
        ),
      ],
      const SizedBox(height: 20),
    ],
  );

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 1,
    surTitre: _guide == null ? 'AURYEL' : coachText('TON GUIDE T’ATTEND'),
    titre: _guide == null ? 'Qu’est-ce qui occupe tes pensées ?' : null,
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_modeLecture)
          AuryelGoldButton(
            key: const Key('entree-suite-lecture'),
            label: 'Recevoir la suite de ma lecture',
            enabled: _lecturePrete && _phrasesVues > _phrasesLecture.length,
            onTap: _continuer,
          )
        else
          AuryelGoldButton(
            key: const Key('entree-continuer'),
            label: _guide == null
                ? 'Continuer'
                : 'Commencer ma guidance offerte',
            enabled: _pret,
            onTap: _continuer,
          ),
        if (_guide != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Tes 3 premières réponses sont offertes, sans obligation d’achat.',
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
        TextButton(
          key: const Key('entree-deja-un-compte'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const EmailAuthScreen()),
          ),
          child: Text(
            'J’ai déjà un compte',
            style: AuryelText.body(fontSize: 14, color: AuryelColors.goldLight),
          ),
        ),
      ],
    ),
    child: SingleChildScrollView(
      controller: _defilement,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _modeLecture && _guide != null
            ? [_blocGuide(_guide!), _blocLecture()]
            : _champsQuestion(),
      ),
    ),
  );

  /// La lecture du guide, phrase après phrase, puis la coupure.
  Widget _blocLecture() {
    if (!_lecturePrete) {
      return Padding(
        key: const Key('entree-lecture-attente'),
        padding: const EdgeInsets.only(top: 18),
        child: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AuryelColors.gold,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                coachText(
                  '${_guide?.name ?? 'Ton guide'} se concentre sur ta lecture…',
                ),
                style: AuryelText.displaySerif(
                  fontSize: 20,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final phrases = _phrasesLecture;
    return Column(
      key: const Key('entree-lecture'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < phrases.length; i++)
          AnimatedOpacity(
            opacity: i < _phrasesVues ? 1 : 0,
            duration: const Duration(milliseconds: 700),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                i == 0 ? '« ${phrases[i]}' : phrases[i],
                style: AuryelText.displaySerif(
                  fontSize: 20,
                  height: 1.35,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ),
        AnimatedOpacity(
          opacity: _phrasesVues > phrases.length ? 1 : 0,
          duration: const Duration(milliseconds: 900),
          child: Container(
            key: const Key('entree-lecture-coupure'),
            margin: const EdgeInsets.only(top: 6, bottom: 8),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AuryelColors.gold.withValues(alpha: 0.35),
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AuryelColors.gold.withValues(alpha: 0.10),
                  Colors.black.withValues(alpha: 0.35),
                ],
              ),
            ),
            child: Text(
              '${widget.lecture!.coupure} »',
              style: AuryelText.displaySerif(
                fontSize: 19,
                height: 1.35,
                color: AuryelColors.textCream,
              ).copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _champsQuestion() => [
    if (_guide != null) _blocGuide(_guide!),
    if (_guide != null && (widget.reponsesRapides ?? const []).isNotEmpty) ...[
      for (final (i, (label, question)) in widget.reponsesRapides!.indexed) ...[
        _ReponseRapide(
          key: Key('entree-rapide-$i'),
          label: label,
          onTap: () {
            _question.text = question;
            _continuer();
          },
        ),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 10),
    ],
    if (widget.theme == null) ...[
      Wrap(
        spacing: 8,
        runSpacing: 10,
        children: [
          for (final s in kEntreeSujets)
            _Pastille(
              key: Key('entree-sujet-${s.id}'),
              label: s.label,
              choisie: _sujet?.id == s.id,
              onTap: () => setState(() {
                if (_sujet?.id != s.id) _guideBrouillon = null;
                _sujet = s;
              }),
            ),
        ],
      ),
      const SizedBox(height: 20),
    ],
    Text(
      _guide == null
          ? 'Ta question'
          : (widget.reponsesRapides ?? const []).isNotEmpty
          ? 'Ou écris ta propre question'
          : 'Quelle question veux-tu poser ?',
      style: AuryelText.bodySecondary(),
    ),
    const SizedBox(height: 6),
    TextField(
      key: const Key('entree-question'),
      controller: _question,
      minLines: 3,
      maxLines: 5,
      maxLength: 500,
      textCapitalization: TextCapitalization.sentences,
      style: AuryelText.bodyText(),
      decoration: _champ(
        _guide == null
            ? 'Écris ta question, même en quelques mots'
            : 'Ce que je n’ose pas demander à voix haute…',
      ),
    ),
    const SizedBox(height: 8),
    Text('Ton prénom (facultatif)', style: AuryelText.bodySecondary()),
    const SizedBox(height: 6),
    TextField(
      key: const Key('entree-prenom'),
      controller: _prenom,
      maxLength: 40,
      textCapitalization: TextCapitalization.words,
      style: AuryelText.bodyText(),
      decoration: _champ('Prénom').copyWith(counterText: ''),
    ),
  ];
}

/// Découpe le début de la lecture en phrases (affichées une à une).
List<String> decouperPhrases(String texte) => texte
    .trim()
    .split(RegExp(r'(?<=[.!?…])\s+'))
    .map((p) => p.trim())
    .where((p) => p.isNotEmpty)
    .toList();

/// Réponse en un appui sous la phrase du guide (« Ma prochaine rencontre »).
class _ReponseRapide extends StatelessWidget {
  const _ReponseRapide({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 54,
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AuryelColors.gold, width: 1.3),
        backgroundColor: AuryelColors.gold.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      child: Text(
        label,
        style: AuryelText.body(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AuryelColors.goldLight,
        ),
      ),
    ),
  );
}

class _Pastille extends StatelessWidget {
  const _Pastille({
    super.key,
    required this.label,
    required this.choisie,
    required this.onTap,
  });
  final String label;
  final bool choisie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: choisie ? AuryelColors.gold : AuryelColors.glassSurface,
    shape: StadiumBorder(
      side: BorderSide(
        color: choisie ? AuryelColors.gold : AuryelColors.glassBorder,
      ),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          label,
          style: AuryelText.body(
            fontSize: 15,
            fontWeight: choisie ? FontWeight.w700 : FontWeight.w500,
            color: choisie
                ? AuryelColors.backgroundDeep
                : AuryelColors.textSecondary,
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Écran 2 — Ton guide
// ---------------------------------------------------------------------------

class EntreeGuideScreen extends StatefulWidget {
  const EntreeGuideScreen({super.key, required this.saisie});
  final EntreeSaisie saisie;

  @override
  State<EntreeGuideScreen> createState() => _EntreeGuideScreenState();
}

class _EntreeGuideScreenState extends State<EntreeGuideScreen> {
  late AdvisorInfo _guide =
      advisorByGuideKey(
        widget.saisie.guideKey ?? widget.saisie.sujet.guideKey,
      ) ??
      kAdvisors.first;

  Future<void> _autreGuide() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => AdvisorChooserScreen(
          currentName: _guide.name,
          onPick: (a) {
            setState(() => _guide = a);
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 2,
    surTitre: kEntreeThemes.any((t) => t.id == widget.saisie.sujet.id)
        ? coachText('TON GUIDE EST PRÊT À T’ACCOMPAGNER')
        : 'POUR TA QUESTION, ON TE PROPOSE',
    surTitreCentre: true,
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuryelGoldButton(
          key: const Key('entree-parler'),
          label: 'Commencer ma guidance offerte',
          onTap: () {
            final saisie = widget.saisie.avecGuide(_guide.guideKey);
            unawaited(EntreeBrouillon.garder(saisie));
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => EntreeInfoScreen(saisie: saisie),
              ),
            );
          },
        ),
        TextButton(
          key: const Key('entree-autre-guide'),
          onPressed: _autreGuide,
          child: Text(
            coachText('Choisir un autre guide'),
            style: AuryelText.body(fontSize: 14, color: AuryelColors.goldLight),
          ),
        ),
      ],
    ),
    child: SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 170,
            height: 170,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AuryelColors.gold, width: 2),
              image: DecorationImage(
                image: AssetImage(_guide.assetPath),
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(_guide.name, style: AuryelText.displaySerif(fontSize: 38)),
          const SizedBox(height: 8),
          Text(
            _guide.tagline,
            textAlign: TextAlign.center,
            style: AuryelText.bodySecondary(),
          ),
          const SizedBox(height: 18),
          Text(
            coachText(
              'Chaque guide a sa façon de lire ta situation. Tu peux changer '
              'quand tu veux.',
            ),
            textAlign: TextAlign.center,
            style: AuryelText.bodySecondary(),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Écran 3 — Ce qu'il faut savoir (1 case)
// ---------------------------------------------------------------------------

const String kEntreeInfoDivertissement =
    'Auryel est un service de divertissement. Il ne prédit rien avec '
    'certitude et ne remplace aucun professionnel.';

class EntreeInfoScreen extends StatefulWidget {
  const EntreeInfoScreen({super.key, required this.saisie});
  final EntreeSaisie saisie;

  @override
  State<EntreeInfoScreen> createState() => _EntreeInfoScreenState();
}

class _EntreeInfoScreenState extends State<EntreeInfoScreen> {
  bool _majeur = false;
  bool _occupe = false;
  String? _erreur;

  void _versCompte() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => EntreeCompteScreen(saisie: widget.saisie),
    ),
  );

  /// iPhone (20/11/2026) : pas d'inscription. Le compte invisible du
  /// téléphone s'ouvre et la discussion démarre tout de suite.
  Future<void> _continuerSansCompte() async {
    if (_occupe) return;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final auth = AuthScope.of(context);
    try {
      if (!auth.isSignedIn) await auth.continueAsGuest();
    } on ApiNetworkException {
      return _echec('Pas de connexion. Vérifie ton réseau et réessaie.');
    } on Object {
      return _echec('Un souci de notre côté. Réessaie dans un instant.');
    }
    if (!mounted) return;
    final erreur = await ouvrirPremiereReponseEntree(
      context,
      widget.saisie,
      nouveauCompte: true,
    );
    if (erreur != null) _echec(erreur);
  }

  void _echec(String message) {
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = message;
    });
  }

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 3,
    surTitre: 'AVANT TA PREMIÈRE RÉPONSE',
    titre: 'Ce qu’il faut savoir',
    bas: entreeSansCompte
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuryelGoldButton(
                key: const Key('entree-recevoir'),
                label: _occupe ? 'Un instant…' : 'Continuer',
                enabled: _majeur && !_occupe,
                onTap: _continuerSansCompte,
              ),
              TextButton(
                key: const Key('entree-info-compte-existant'),
                onPressed: _majeur && !_occupe ? _versCompte : null,
                child: Text(
                  'J’ai déjà un compte',
                  style: AuryelText.body(
                    fontSize: 14,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
            ],
          )
        : AuryelGoldButton(
            key: const Key('entree-recevoir'),
            label: 'Continuer',
            enabled: _majeur,
            onTap: _versCompte,
          ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 11/11/2026 : décision de l'éditeur (avis de son avocat) : aucune
          // mention IA dans l'appli, l'information figure dans les CGU.
          for (final ligne in const [kEntreeInfoDivertissement])
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 02/12/2026 : plus de symbole « ✦ », un simple point doré.
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 12),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AuryelColors.gold,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Expanded(child: Text(ligne, style: AuryelText.bodyText())),
                ],
              ),
            ),
          const SizedBox(height: 4),
          InkWell(
            key: const Key('entree-case-18'),
            onTap: () => setState(() => _majeur = !_majeur),
            child: Row(
              children: [
                Checkbox(
                  value: _majeur,
                  onChanged: (v) => setState(() => _majeur = v ?? false),
                  activeColor: AuryelColors.gold,
                  checkColor: AuryelColors.backgroundDeep,
                  side: const BorderSide(color: AuryelColors.gold),
                ),
                Expanded(
                  child: Text(
                    'J’ai 18 ans ou plus',
                    style: AuryelText.bodyText(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            children: [
              _LienDoc(
                key: const Key('entree-cgu'),
                label: 'Conditions générales',
                titre: 'Conditions générales',
                texte: texteLegal(kTermsInAppText),
              ),
              _LienDoc(
                key: const Key('entree-confidentialite'),
                label: 'Confidentialité',
                titre: 'Politique de confidentialité',
                texte: texteLegal(kPrivacyPolicyInAppText),
              ),
            ],
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 14),
            Text(
              _erreur!,
              key: const Key('entree-info-erreur'),
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Écran 4 — Crée ton espace (compte obligatoire, sans quitter l'appli)
// ---------------------------------------------------------------------------

class EntreeCompteScreen extends StatefulWidget {
  const EntreeCompteScreen({super.key, required this.saisie});
  final EntreeSaisie saisie;

  @override
  State<EntreeCompteScreen> createState() => _EntreeCompteScreenState();
}

class _EntreeCompteScreenState extends State<EntreeCompteScreen> {
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  final _focusMotDePasse = FocusNode();
  bool _masque = true;
  bool _occupe = false;
  bool _compteExiste = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'onboarding_step',
        properties: const {'step': 'entree_compte', 'index': 4},
      ),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _focusMotDePasse.dispose();
    super.dispose();
  }

  bool get _formulaireValide =>
      _email.text.trim().contains('@') && _motDePasse.text.length >= 8;

  void _echec(String message, {bool compteExiste = false}) {
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = message;
      _compteExiste = compteExiste;
    });
  }

  Future<void> _creerAvecEmail() async {
    if (!_formulaireValide || _occupe) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _occupe = true;
      _erreur = null;
      _compteExiste = false;
    });
    final auth = AuthScope.of(context);
    try {
      await auth.registerWithPassword(_email.text.trim(), _motDePasse.text);
      _motDePasse.clear();
    } on ApiException catch (e) {
      if (e.statusCode == 400 && e.code == 'invalid_email') {
        return _echec('Adresse e-mail invalide.');
      }
      if (e.statusCode == 400 && e.code == 'weak_password') {
        return _echec('Le mot de passe doit contenir au moins 8 caractères.');
      }
      if (e.statusCode == 409 && e.code == 'email_taken') {
        return _echec(
          'Un compte existe déjà avec cette adresse e-mail.',
          compteExiste: true,
        );
      }
      if (e.statusCode == 409 && e.code == 'installation_already_registered') {
        return _echec(
          'Un compte existe déjà sur ce téléphone. Connecte-toi avec ce '
          'compte.',
          compteExiste: true,
        );
      }
      if (e.statusCode == 429) {
        return _echec(
          'Trop de tentatives. Patiente quelques minutes avant de réessayer.',
        );
      }
      if (e is ApiNetworkException) {
        return _echec('Pas de connexion. Vérifie ton réseau et réessaie.');
      }
      return _echec('Création impossible pour le moment. Réessaie.');
    } on Object {
      return _echec('Une erreur est survenue. Réessaie.');
    }
    await _ouvrirPremiereReponse(nouveauCompte: true);
  }

  Future<void> _apresGoogle(GoogleSignInOutcome outcome) async {
    if (outcome == GoogleSignInOutcome.newAccount) {
      await _ouvrirPremiereReponse(nouveauCompte: true);
      return;
    }
    await _apresCompteExistant();
  }

  Future<void> _dejaUnCompte() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const EmailAuthScreen(returnToOnboarding: true),
      ),
    );
    if (!mounted) return;
    final auth = AuthScope.of(context);
    if (ok == true) {
      await _ouvrirPremiereReponse(nouveauCompte: false);
    } else if (auth.isSignedIn) {
      // Compte ouvert mais sans guide (créé puis abandonné) : on le complète.
      await _ouvrirPremiereReponse(nouveauCompte: true);
    }
  }

  Future<void> _apresCompteExistant() async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final result = await finishExistingAccountLogin(
      auth: AuthScope.of(context),
      state: AuryelStateScope.of(context),
      consultation: ConsultationScope.maybeOf(context),
      forOnboarding: true,
    );
    if (!mounted) return;
    switch (result) {
      case PostLoginOutcome.ready:
        await _ouvrirPremiereReponse(nouveauCompte: false);
      case PostLoginOutcome.guideMissing:
        await _ouvrirPremiereReponse(nouveauCompte: true);
      case PostLoginOutcome.unauthorized:
        _echec('Une erreur est survenue. Réessaie.');
    }
  }

  /// Compte prêt : case 18 ans, guide, prénom, puis la discussion s'ouvre et
  /// la question de l'écran 1 part toute seule.
  Future<void> _ouvrirPremiereReponse({required bool nouveauCompte}) async {
    if (!mounted) return;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final erreur = await ouvrirPremiereReponseEntree(
      context,
      widget.saisie,
      nouveauCompte: nouveauCompte,
    );
    if (erreur != null) _echec(erreur);
  }

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 4,
    surTitre: 'POUR RECEVOIR TA RÉPONSE',
    titre: 'Crée ton espace',
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuryelGoldButton(
          key: const Key('entree-creer-email'),
          label: _occupe ? 'Un instant…' : 'Continuer avec mon e-mail',
          enabled: _formulaireValide && !_occupe,
          onTap: _creerAvecEmail,
        ),
        TextButton(
          key: const Key('entree-compte-existant'),
          onPressed: _occupe ? null : _dejaUnCompte,
          child: Text(
            _compteExiste ? 'Se connecter' : 'J’ai déjà un compte',
            style: AuryelText.body(fontSize: 14, color: AuryelColors.goldLight),
          ),
        ),
      ],
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ta consultation y sera gardée : tu la retrouves quand tu veux, '
            'même sur un autre téléphone.',
            style: AuryelText.bodySecondary(),
          ),
          const SizedBox(height: 20),
          GoogleSignInButton(
            enabled: !_occupe,
            onSignedIn: _apresGoogle,
            onError: _echec,
          ),
          AuthEmailField(
            controller: _email,
            enabled: !_occupe,
            autofocus: false,
            onChanged: () => setState(() => _erreur = null),
            onSubmitted: _focusMotDePasse.requestFocus,
          ),
          const SizedBox(height: 18),
          AuthPasswordField(
            controller: _motDePasse,
            focusNode: _focusMotDePasse,
            enabled: !_occupe,
            obscure: _masque,
            newPassword: true,
            onToggleObscure: () => setState(() => _masque = !_masque),
            onChanged: () => setState(() => _erreur = null),
            onSubmitted: _creerAvecEmail,
          ),
          const SizedBox(height: 8),
          Text(
            'Au moins 8 caractères.',
            style: AuryelText.body(
              fontSize: 11.5,
              color: AuryelColors.textMuted,
            ),
          ),
          if (_erreur != null) ...[
            const SizedBox(height: 14),
            Text(
              _erreur!,
              key: const Key('entree-erreur'),
              style: AuryelText.body(
                fontSize: 13,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Commun aux écrans 3 (iPhone, sans compte) et 4 : enregistre la case
/// 18 ans, le guide et le prénom, puis ouvre l'accueil et la discussion où
/// la question part toute seule. Renvoie un message d'erreur, ou null.
Future<String?> ouvrirPremiereReponseEntree(
  BuildContext context,
  EntreeSaisie saisie, {
  required bool nouveauCompte,
}) async {
  final auth = AuthScope.of(context);
  final state = AuryelStateScope.of(context);
  final navigator = Navigator.of(context);
  final guide = advisorByGuideKey(saisie.guideKey) ?? kAdvisors.first;
  await AiConsentStore.recordConsent();
  // La case 18 ans doit être enregistrée AVANT la 1re question (contrôle
  // 18+ du serveur). Sans réseau : on reste ici, rien n'est perdu.
  final majeur = await auth.syncProfileFields(
    adultConfirmed: true,
    prenom: nouveauCompte && saisie.prenom.isNotEmpty ? saisie.prenom : null,
  );
  if (majeur != ProfileSyncOutcome.ok) {
    return 'Pas de connexion. Vérifie ton réseau et réessaie.';
  }
  if (nouveauCompte) {
    // Installée par le lien d'une amie : 3 réponses offertes (étape 8).
    await InvitationAuto.appliquer(auth);
    // Installée par un lien partenaire : code appliqué tout seul.
    await PartnerLinkAuto.appliquer(auth);
    await auth.syncGuide(guide: guide.guideKey);
    if (saisie.prenom.isNotEmpty) await state.setFirstName(saisie.prenom);
    state.selectAdvisor(guide.name);
    await state.completeOnboarding(userId: auth.account?.userId);
  }
  if (!context.mounted) return null;
  final userId = auth.account?.userId ?? state.userId ?? '';
  await EntreeBrouillon.effacer();
  // Accueil (sans fenêtre au démarrage), puis la discussion par-dessus :
  // la 1re bulle sera la réponse du guide à la question déjà écrite.
  navigator.pushAndRemoveUntil(
    MaterialPageRoute<void>(
      builder: (_) => const AiConsentGate(
        child: MainNavShell(suppressStartupPrompts: true),
      ),
    ),
    (route) => false,
  );
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => ChatScreen(
        advisor: guide,
        playIntroAudio: false,
        // Présentation vocale en message vocal (écoutée sur appui), puis
        // la question de l'écran 1 et la réponse : rien n'attend le vocal.
        messageVocalEnTete: true,
        resumeQuestion: PendingQuestion(
          userId: userId,
          guideKey: guide.guideKey,
          message: saisie.question,
          savedAt: DateTime.now(),
        ),
      ),
    ),
  );
  return null;
}

/// Petit lien discret vers un texte légal (écran 3).
class _LienDoc extends StatelessWidget {
  const _LienDoc({
    super.key,
    required this.label,
    required this.titre,
    required this.texte,
  });
  final String label;
  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LegalDocumentScreen(title: titre, body: texte),
      ),
    ),
    // 17/11/2026 (relecture visuelle) : 14, plus clair, zone de 44 de haut.
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Text(
          label,
          style: AuryelText.body(
            fontSize: 14,
            color: const Color(0xFFD5CFDF),
          ).copyWith(decoration: TextDecoration.underline),
        ),
      ),
    ),
  );
}
