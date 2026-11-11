import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Programme partenaires (30/10/2026) : code saisi AVANT le premier achat,
/// 1 consultation (15 réponses) offerte une seule fois. Conditions :
/// auryelvoyance.com/conditions-partenaires. Jamais proposé dans le chat
/// (garde-fou détresse inchangé).

/// « luna » -> « LUNA » ; `null` si le format est invalide (3 à 16 lettres
/// ou chiffres, même règle que le serveur).
String? normalizePartnerCode(String raw) {
  final code = raw.trim().toUpperCase();
  return RegExp(r'^[A-Z0-9]{3,16}$').hasMatch(code) ? code : null;
}

String partnerCodeSuccessMessage(String code) =>
    'Code $code activé : 1 consultation offerte';

/// Message affiché pour un refus du serveur (ou une panne réseau).
String partnerCodeErrorMessage(Object error) {
  if (error is ApiException) {
    switch (error.code) {
      case 'invalid_code':
        return 'Ce code n’existe pas ou n’est plus actif.';
      case 'already_referred':
        return 'Un code partenaire est déjà enregistré sur ton compte.';
      case 'already_purchased':
        return 'Le code partenaire se saisit avant le premier achat.';
      case 'own_code':
        return 'Tu ne peux pas utiliser ton propre code.';
    }
  }
  return 'Connexion impossible. Réessaie dans un instant.';
}

/// Champ code + bouton « Activer ». [onApply] appelle le serveur ; en cas de
/// succès [onActivated] reçoit le résultat (le parent masque le champ).
class PartnerCodeField extends StatefulWidget {
  const PartnerCodeField({
    super.key,
    required this.onApply,
    required this.onActivated,
  });

  final Future<ReferralResult> Function(String code) onApply;
  final ValueChanged<ReferralResult> onActivated;

  @override
  State<PartnerCodeField> createState() => _PartnerCodeFieldState();
}

class _PartnerCodeFieldState extends State<PartnerCodeField> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = normalizePartnerCode(_ctrl.text);
    if (code == null) {
      setState(() => _error = 'Le code contient 3 à 16 lettres ou chiffres.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onApply(code);
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onActivated(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = partnerCodeErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PartnerCodeInput(
          key: const Key('partner-code-input'),
          controller: _ctrl,
          enabled: !_busy,
          onSubmitted: _submit,
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            key: const Key('partner-code-error'),
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
        const SizedBox(height: 14),
        AuryelGoldButton(
          key: const Key('partner-code-submit'),
          label: _busy ? 'Vérification…' : 'Activer',
          onTap: _submit,
          enabled: !_busy,
        ),
      ],
    );
  }
}

/// Zone de saisie seule (majuscules, 16 caractères), partagée avec
/// l'inscription où le code est envoyé après la création du compte.
class PartnerCodeInput extends StatelessWidget {
  const PartnerCodeInput({
    super.key,
    required this.controller,
    this.enabled = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      enableSuggestions: false,
      maxLength: 16,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
        TextInputFormatter.withFunction(
          (_, v) => v.copyWith(text: v.text.toUpperCase()),
        ),
      ],
      onSubmitted: (_) => onSubmitted?.call(),
      style: AuryelText.body(
        fontSize: 16,
        letterSpacing: 2,
        color: AuryelColors.textCream,
      ),
      decoration: const InputDecoration(hintText: 'Ex. LUNA', counterText: ''),
    );
  }
}
