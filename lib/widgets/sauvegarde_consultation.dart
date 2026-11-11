// Sauvegarde d'une consultation commencée sans compte (10/11/2026, plan 90
// jours étape 4, maquette écran 4) : bandeau sous la 1re réponse du guide,
// puis code à 6 chiffres reçu par e-mail. L'e-mail est posé sur le MÊME
// compte : la consultation, le guide et le temps restent. Pas de mot de passe.

import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Bandeau discret affiché sous la 1re réponse quand le compte est invité.
class SauvegardeBandeau extends StatelessWidget {
  const SauvegardeBandeau({
    super.key,
    required this.onSauvegarder,
    required this.onPlusTard,
  });

  final VoidCallback onSauvegarder;
  final VoidCallback onPlusTard;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('sauvegarde-bandeau'),
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sauvegarde ta consultation pour la retrouver plus tard.',
          style: AuryelText.body(fontSize: 13.5, color: AuryelColors.textCream),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const Key('sauvegarde-code-email'),
                style: FilledButton.styleFrom(
                  backgroundColor: AuryelColors.textCream,
                  foregroundColor: AuryelColors.backgroundDeep,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onSauvegarder,
                child: const Text('Code par e-mail'),
              ),
            ),
            const SizedBox(width: 10),
            TextButton(
              key: const Key('sauvegarde-plus-tard'),
              onPressed: onPlusTard,
              child: Text(
                'Plus tard',
                style: AuryelText.body(
                  fontSize: 13.5,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Fenêtre de sauvegarde : e-mail, puis code. Rend `true` si sauvegardé.
Future<bool> ouvrirSauvegarde(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AuryelColors.backgroundMid,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    // SafeArea : le bouton ne passe pas sous la barre de navigation Android.
    builder: (_) => const SafeArea(top: false, child: _SauvegardeFeuille()),
  );
  return ok ?? false;
}

class _SauvegardeFeuille extends StatefulWidget {
  const _SauvegardeFeuille();

  @override
  State<_SauvegardeFeuille> createState() => _SauvegardeFeuilleState();
}

class _SauvegardeFeuilleState extends State<_SauvegardeFeuille> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeEnvoye = false;
  bool _occupe = false;
  String? _erreur;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  String _message(Object e) {
    if (e is ApiException) {
      switch (e.code) {
        case 'invalid_email':
          return 'Cette adresse e-mail n’est pas valide.';
        case 'email_taken':
          return 'Cette adresse a déjà un compte Auryel. Utilise une autre '
              'adresse, ou connecte-toi avec ce compte depuis le Profil.';
        case 'invalid_code':
          return 'Code incorrect ou expiré.';
        case 'too_many_requests':
          return 'Trop de demandes. Réessaie dans une heure.';
      }
      if (e.message != null && e.message!.isNotEmpty) return e.message!;
    }
    return 'Pas de connexion. Vérifie ton réseau et réessaie.';
  }

  Future<void> _envoyerCode() async {
    final email = _email.text.trim();
    if (email.isEmpty || _occupe) return;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      await AuthScope.of(context).requestGuestSaveCode(email);
      if (!mounted) return;
      setState(() {
        _codeEnvoye = true;
        _occupe = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _erreur = _message(e);
      });
    }
  }

  Future<void> _verifier() async {
    final code = _code.text.trim();
    if (code.length != 6 || _occupe) return;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      await AuthScope.of(context).verifyGuestSaveCode(_email.text.trim(), code);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Ta consultation est sauvegardée.')),
      );
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _occupe = false;
        _erreur = _message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      22,
      18,
      22,
      22 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sauvegarder ma consultation',
          style: AuryelText.displaySerif(fontSize: 26),
        ),
        const SizedBox(height: 8),
        Text(
          _codeEnvoye
              ? 'Entre le code à 6 chiffres reçu à ${_email.text.trim()}.'
              : 'Tu recevras un code par e-mail. Pas de mot de passe à créer.',
          style: AuryelText.bodySecondary(),
        ),
        const SizedBox(height: 14),
        if (!_codeEnvoye)
          TextField(
            key: const Key('sauvegarde-email'),
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            style: AuryelText.bodyText(),
            decoration: const InputDecoration(hintText: 'ton@email.fr'),
            onSubmitted: (_) => _envoyerCode(),
          )
        else
          TextField(
            key: const Key('sauvegarde-code'),
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            style: AuryelText.bodyText(),
            decoration: const InputDecoration(hintText: '123456'),
            onSubmitted: (_) => _verifier(),
          ),
        if (_erreur != null) ...[
          const SizedBox(height: 6),
          Text(
            _erreur!,
            key: const Key('sauvegarde-erreur'),
            style: AuryelText.body(fontSize: 13, color: AuryelColors.goldLight),
          ),
        ],
        const SizedBox(height: 14),
        AuryelGoldButton(
          key: const Key('sauvegarde-valider'),
          label: _occupe
              ? 'Un instant…'
              : (_codeEnvoye ? 'Sauvegarder' : 'Recevoir le code'),
          enabled: !_occupe,
          onTap: _codeEnvoye ? _verifier : _envoyerCode,
        ),
      ],
    ),
  );
}

/// Achat (10/11/2026) : un compte invité sauvegarde d'abord sa consultation
/// (sinon un achat serait perdu en changeant de téléphone), puis l'achat
/// continue. Compte déjà sauvegardé : l'achat part tout de suite.
Future<void> apresSauvegarde(
  BuildContext context,
  FutureOr<void> Function() achat,
) async {
  final account = AuthScope.maybeOf(context)?.account;
  if (account != null && account.isGuest) {
    final ok = await ouvrirSauvegarde(context);
    if (!ok) return;
  }
  await achat();
}
