// Entrée en 4 écrans (10/11/2026, plan 90 jours étape 4, maquette validée
// `maquettes/refonte-2026-11-10/planche.png`, écrans 1 à 4) :
//   1. Ta question : sujet + question libre + prénom facultatif ;
//   2. Ton guide : guide recommandé pour le sujet, modifiable ;
//   3. Ce qu'il faut savoir : IA, transmission, divertissement, case 18 ans ;
//   4. la discussion s'ouvre et la 1re bulle est la réponse du guide.
// Aucun mot de passe avant la réponse : compte INVITÉ (un par téléphone),
// sauvegardé ensuite par un code reçu par e-mail.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../analytics/first_party_analytics.dart';
import '../../api/api_client.dart';
import '../../data/ai_consent_store.dart';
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
import 'email_auth_screen.dart';

/// Un sujet de l'écran 1 et le guide qu'il recommande.
class EntreeSujet {
  const EntreeSujet(this.id, this.label, this.guideKey);
  final String id;
  final String label;
  final String guideKey;
}

const List<EntreeSujet> kEntreeSujets = [
  EntreeSujet('amour', 'Amour', 'selena'),
  EntreeSujet('ex', 'Un ex', 'luna'),
  EntreeSujet('travail', 'Travail', 'maia'),
  EntreeSujet('argent', 'Argent', 'maia'),
  EntreeSujet('famille', 'Famille', 'raphael'),
  EntreeSujet('decision', 'Une décision', 'orion'),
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
      for (var i = 1; i <= 3; i++)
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
  const EntreeQuestionScreen({super.key});

  @override
  State<EntreeQuestionScreen> createState() => _EntreeQuestionScreenState();
}

class _EntreeQuestionScreenState extends State<EntreeQuestionScreen> {
  EntreeSujet? _sujet;
  final _question = TextEditingController();
  final _prenom = TextEditingController();

  @override
  void initState() {
    super.initState();
    _question.addListener(() => setState(() {}));
    unawaited(
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
        'onboarding_step',
        properties: const {'step': 'entree_question', 'index': 1},
      ),
    );
  }

  @override
  void dispose() {
    _question.dispose();
    _prenom.dispose();
    super.dispose();
  }

  bool get _pret => _sujet != null && _question.text.trim().length >= 3;

  void _continuer() {
    final sujet = _sujet;
    if (sujet == null || !_pret) return;
    final saisie = EntreeSaisie(
      sujet: sujet,
      question: _question.text.trim(),
      prenom: _prenom.text.trim(),
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EntreeGuideScreen(saisie: saisie),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 1,
    surTitre: 'AURYEL',
    titre: 'Qu’est-ce qui occupe tes pensées ?',
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuryelGoldButton(
          key: const Key('entree-continuer'),
          label: 'Continuer',
          enabled: _pret,
          onTap: _continuer,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              for (final s in kEntreeSujets)
                _Pastille(
                  key: Key('entree-sujet-${s.id}'),
                  label: s.label,
                  choisie: _sujet?.id == s.id,
                  onTap: () => setState(() => _sujet = s),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Text('Ta question', style: AuryelText.bodySecondary()),
          const SizedBox(height: 6),
          TextField(
            key: const Key('entree-question'),
            controller: _question,
            minLines: 3,
            maxLines: 5,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            style: AuryelText.bodyText(),
            decoration: _champ('Écris ta question, même en quelques mots'),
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
        ],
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
      advisorByGuideKey(widget.saisie.sujet.guideKey) ?? kAdvisors.first;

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
    surTitre: 'POUR TA QUESTION, ON TE PROPOSE',
    surTitreCentre: true,
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuryelGoldButton(
          key: const Key('entree-parler'),
          label: 'Parler à ${_guide.name}',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => EntreeInfoScreen(
                saisie: widget.saisie.avecGuide(_guide.guideKey),
              ),
            ),
          ),
        ),
        TextButton(
          key: const Key('entree-autre-guide'),
          onPressed: _autreGuide,
          child: Text(
            'Choisir un autre guide',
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
            'Chaque guide a sa façon de lire ta situation. Tu peux changer '
            'quand tu veux.',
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

const String kEntreeInfoIa =
    'Tes guides sont des guides virtuels : leurs réponses sont écrites par '
    'une intelligence artificielle.';
const String kEntreeInfoTransmission =
    'Tes messages (et les photos que tu envoies) sont transmis à notre '
    'prestataire d’IA pour écrire les réponses.';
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
  bool _envoi = false;
  String? _erreur;

  Future<void> _recevoir() async {
    if (!_majeur || _envoi) return;
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final auth = AuthScope.of(context);
    final state = AuryelStateScope.of(context);
    final navigator = Navigator.of(context);
    final saisie = widget.saisie;
    final guide = advisorByGuideKey(saisie.guideKey) ?? kAdvisors.first;
    try {
      await AiConsentStore.recordConsent();
      await auth.startGuest();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'installation_already_registered') {
        setState(() {
          _envoi = false;
          _erreur =
              'Un compte existe déjà sur ce téléphone. Connecte-toi pour '
              'retrouver tes consultations.';
        });
        return;
      }
      setState(() {
        _envoi = false;
        _erreur = 'Le service est momentanément indisponible. Réessaie.';
      });
      return;
    } on Object {
      if (!mounted) return;
      setState(() {
        _envoi = false;
        _erreur = 'Pas de connexion. Vérifie ton réseau et réessaie.';
      });
      return;
    }
    // Profil : guide et prénom (facultatif). Aucune date de naissance.
    unawaited(auth.syncGuide(guide: guide.guideKey));
    if (saisie.prenom.isNotEmpty) {
      unawaited(auth.syncProfileFields(prenom: saisie.prenom));
      await state.setFirstName(saisie.prenom);
    }
    state.selectAdvisor(guide.name);
    await state.completeOnboarding(userId: auth.account?.userId);
    if (!mounted) return;
    final userId = auth.account?.userId ?? state.userId ?? '';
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
          resumeQuestion: PendingQuestion(
            userId: userId,
            guideKey: guide.guideKey,
            message: saisie.question,
            savedAt: DateTime.now(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _EntreePage(
    etape: 3,
    surTitre: 'AVANT TA PREMIÈRE RÉPONSE',
    titre: 'Ce qu’il faut savoir',
    bas: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_erreur != null) ...[
          Text(
            _erreur!,
            key: const Key('entree-erreur'),
            textAlign: TextAlign.center,
            style: AuryelText.body(fontSize: 13, color: AuryelColors.goldLight),
          ),
          if (_erreur!.startsWith('Un compte existe déjà'))
            TextButton(
              key: const Key('entree-se-connecter'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EmailAuthScreen(),
                ),
              ),
              child: Text(
                'Se connecter',
                style: AuryelText.body(
                  fontSize: 14,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          const SizedBox(height: 8),
        ],
        AuryelGoldButton(
          key: const Key('entree-recevoir'),
          label: _envoi ? 'Un instant…' : 'Recevoir ma réponse',
          enabled: _majeur && !_envoi,
          onTap: _recevoir,
        ),
        const SizedBox(height: 10),
        Text(
          'Pas de compte à créer maintenant.',
          textAlign: TextAlign.center,
          style: AuryelText.bodySecondary(),
        ),
      ],
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final ligne in const [
            kEntreeInfoIa,
            kEntreeInfoTransmission,
            kEntreeInfoDivertissement,
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2, right: 10),
                    child: Text(
                      '✦',
                      style: TextStyle(color: AuryelColors.gold, fontSize: 15),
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
        ],
      ),
    ),
  );
}
