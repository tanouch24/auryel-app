// « J'ai un code » (iPhone, 18/11/2026).
//
// Sur Android, le code du tirage fait sur la page web arrive tout seul par
// Google Play. Sur iPhone, rien ne passe par l'App Store : la page web copie
// le code, la personne installe Auryel puis le colle ici. Ensuite, même
// parcours qu'Android (un seul écran d'inscription, puis le résultat).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/tirage_web.dart';
import '../screens/onboarding/tirage_web_arrivee_screen.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Lien discret « J'ai un code de tirage », en haut du 1er écran (iPhone).
class CodeTirageWebLien extends StatelessWidget {
  const CodeTirageWebLien({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    key: const Key('code-tirage-web-lien'),
    onPressed: () => ouvrirSaisieCodeTirageWeb(context),
    style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
    child: Text(
      'J’ai un code',
      style: AuryelText.body(fontSize: 13.5, color: AuryelColors.goldLight),
    ),
  );
}

/// Fenêtre de saisie ; un code valide ouvre l'arrivée « page web ».
Future<void> ouvrirSaisieCodeTirageWeb(BuildContext context) async {
  final navigator = Navigator.of(context);
  final code = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AuryelColors.backgroundMid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _SaisieCode(),
  );
  if (code == null) return;
  await TirageWebArrivee.garder(code);
  navigator.pushReplacement(
    MaterialPageRoute<void>(builder: (_) => TirageWebArriveeScreen(code: code)),
  );
}

class _SaisieCode extends StatefulWidget {
  const _SaisieCode();

  @override
  State<_SaisieCode> createState() => _SaisieCodeState();
}

class _SaisieCodeState extends State<_SaisieCode> {
  final _champ = TextEditingController();
  String? _erreur;

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  Future<void> _coller() async {
    var texte = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      texte = (data?.text ?? '').trim();
    } catch (_) {}
    if (!mounted) return;
    if (texte.isEmpty) {
      setState(
        () => _erreur =
            'Rien à coller. Copie d’abord ton code sur la page de ton '
            'tirage, ou écris-le ici.',
      );
      return;
    }
    setState(() => _champ.text = texte);
    _valider();
  }

  void _valider() {
    final code = codeWebDepuisTexte(_champ.text);
    if (code == null) {
      setState(
        () => _erreur =
            'Ce code ne fonctionne pas. Copie-le de nouveau sur la page de '
            'ton tirage.',
      );
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      22,
      24,
      18 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ton tirage du site',
            textAlign: TextAlign.center,
            style: AuryelText.displaySerif(fontSize: 26),
          ),
          const SizedBox(height: 8),
          Text(
            'Colle le code copié sur la page de ton tirage pour retrouver '
            'ton résultat.',
            textAlign: TextAlign.center,
            style: AuryelText.bodySecondary(),
          ),
          const SizedBox(height: 18),
          TextField(
            key: const Key('code-tirage-web-champ'),
            controller: _champ,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _valider(),
            style: AuryelText.body(fontSize: 16),
            decoration: InputDecoration(
              hintText: 'Ton code',
              errorText: _erreur,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          AuryelGoldButton(
            key: const Key('code-tirage-web-coller'),
            label: 'Coller mon code',
            onTap: _coller,
          ),
          const SizedBox(height: 6),
          TextButton(
            key: const Key('code-tirage-web-valider'),
            onPressed: _valider,
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: Text(
              'Voir mon résultat',
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
