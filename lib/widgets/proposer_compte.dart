import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';
import '../screens/adult_gate.dart';
import '../screens/onboarding/email_auth_screen.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'auth_fields.dart';
import 'gold_button.dart';
import 'onboarding_scaffold.dart';

/// Compte invisible (iPhone, 20/11/2026, règle Apple 5.1.1(v)) : l'appli
/// marche sans inscription. On PROPOSE de créer un compte, sans jamais
/// l'imposer : après la 1re réponse du guide, après un achat, et dans le
/// profil. Créer le compte garde le même compte (discussions, crédits).
const String kProposerCompteTexte =
    'Crée ton compte pour retrouver tes discussions sur un autre téléphone.';

/// Moments où la proposition s'affiche (une seule fois chacun).
enum MomentProposerCompte { premiereReponse, achat }

String _cle(MomentProposerCompte m) => 'proposer_compte_${m.name}_v1';

/// Montre la proposition (feuille en bas d'écran) si le compte est invisible
/// et qu'elle n'a pas déjà été montrée à ce moment-là. Ne bloque jamais.
Future<void> proposerCompteSiInvite(
  BuildContext context,
  MomentProposerCompte moment,
) async {
  final auth = AuthScope.maybeOf(context);
  if (auth == null || !auth.isGuest) return;
  // Après un achat : proposée à chaque nouvel achat. Après la 1re réponse :
  // une seule fois.
  if (moment == MomentProposerCompte.premiereReponse) {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_cle(moment)) ?? false) return;
      await prefs.setBool(_cle(moment), true);
    } catch (_) {
      return;
    }
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AuryelColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              moment == MomentProposerCompte.achat
                  ? 'Ton achat est sur ce téléphone'
                  : 'Garde tes discussions',
              style: AuryelText.displaySerif(fontSize: 26),
            ),
            const SizedBox(height: 10),
            Text(kProposerCompteTexte, style: AuryelText.bodySecondary()),
            const SizedBox(height: 6),
            Text(
              moment == MomentProposerCompte.achat
                  ? 'Ton achat reste sur ce téléphone en attendant.'
                  : 'Ta première réponse t’a été offerte. Pour recevoir la '
                        'suite, il te faut un compte.',
              style: AuryelText.body(
                fontSize: 12.5,
                color: AuryelColors.textMuted,
              ),
            ),
            const SizedBox(height: 20),
            AuryelGoldButton(
              key: const Key('proposer-compte-creer'),
              label: 'Créer mon compte',
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(ouvrirCreationCompte(context));
              },
            ),
            TextButton(
              key: const Key('proposer-compte-plus-tard'),
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Plus tard',
                style: AuryelText.body(
                  fontSize: 14,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> ouvrirCreationCompte(BuildContext context) async {
  if (!context.mounted) return;
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const CreerCompteScreen()));
}

/// Carte du profil, visible seulement pour un compte invisible.
class ProposerCompteCarte extends StatelessWidget {
  const ProposerCompteCarte({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.maybeOf(context);
    if (auth == null || !auth.isGuest) return const SizedBox.shrink();
    return Container(
      key: const Key('profil-creer-compte'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.goldLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tu utilises Auryel sans compte',
            style: AuryelText.displaySerif(fontSize: 22),
          ),
          const SizedBox(height: 8),
          Text(kProposerCompteTexte, style: AuryelText.bodySecondary()),
          const SizedBox(height: 16),
          AuryelGoldButton(
            key: const Key('profil-creer-compte-bouton'),
            label: 'Créer mon compte',
            onTap: () => ouvrirCreationCompte(context),
          ),
          TextButton(
            key: const Key('profil-compte-existant'),
            onPressed: () => ouvrirConnexionDepuisInvite(context),
            child: Text(
              'J’ai déjà un compte',
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Connexion à un compte existant depuis le compte invisible. Le compte
/// invisible reste lié au téléphone (rien n'est perdu).
Future<void> ouvrirConnexionDepuisInvite(BuildContext context) async {
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => const EmailAuthScreen(returnToOnboarding: true),
    ),
  );
  if (ok != true || !context.mounted) return;
  ConsultationScope.maybeOf(context)?.reset();
  await Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const AdultGate()),
    (route) => false,
  );
}

/// Création du compte depuis le compte invisible : e-mail + mot de passe.
class CreerCompteScreen extends StatefulWidget {
  const CreerCompteScreen({super.key, this.pourContinuer = false});

  /// Après la 1re réponse offerte sans compte : le compte est nécessaire pour
  /// recevoir la suite (décision de Nathanyel du 21/11/2026).
  final bool pourContinuer;

  @override
  State<CreerCompteScreen> createState() => _CreerCompteScreenState();
}

class _CreerCompteScreenState extends State<CreerCompteScreen> {
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  final _focusMotDePasse = FocusNode();
  bool _masque = true;
  bool _occupe = false;
  bool _emailPris = false;
  String? _erreur;

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    _focusMotDePasse.dispose();
    super.dispose();
  }

  bool get _valide =>
      _email.text.trim().contains('@') && _motDePasse.text.length >= 8;

  void _echec(String message, {bool emailPris = false}) {
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _erreur = message;
      _emailPris = emailPris;
    });
  }

  Future<void> _creer() async {
    if (!_valide || _occupe) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _occupe = true;
      _erreur = null;
      _emailPris = false;
    });
    final auth = AuthScope.of(context);
    try {
      await auth.convertGuest(_email.text.trim(), _motDePasse.text);
      _motDePasse.clear();
    } on ApiNetworkException {
      return _echec('Pas de connexion. Vérifie ton réseau et réessaie.');
    } on ApiException catch (e) {
      if (e.code == 'invalid_email') {
        return _echec('Adresse e-mail invalide.');
      }
      if (e.code == 'weak_password') {
        return _echec('Le mot de passe doit contenir au moins 8 caractères.');
      }
      if (e.code == 'email_taken') {
        return _echec(
          'Un compte existe déjà avec cette adresse e-mail. Connecte-toi '
          'avec ce compte.',
          emailPris: true,
        );
      }
      if (e.statusCode == 429) {
        return _echec(
          'Trop de tentatives. Patiente quelques minutes avant de réessayer.',
        );
      }
      return _echec('Création impossible pour le moment. Réessaie.');
    } on Object {
      return _echec('Une erreur est survenue. Réessaie.');
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Ton compte est créé. Tes discussions sont gardées.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OnboardingScaffold(
    step: 1,
    totalSteps: 1,
    showProgress: false,
    title: widget.pourContinuer
        ? 'Crée ton compte pour continuer'
        : 'Crée ton compte',
    subtitle: widget.pourContinuer
        ? 'Ta première réponse t’a été offerte. Pour recevoir la suite, '
              'crée ton compte : ta question est gardée et part dès que '
              'c’est fait.'
        : 'Tu retrouves tes discussions et tes achats sur un autre '
              'téléphone. Rien n’est perdu de ce que tu as déjà fait.',
    ctaLabel: _occupe ? 'Un instant…' : 'Créer mon compte',
    ctaEnabled: _valide && !_occupe,
    onCta: _creer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          onSubmitted: _creer,
        ),
        const SizedBox(height: 8),
        Text(
          'Au moins 8 caractères.',
          style: AuryelText.body(fontSize: 11.5, color: AuryelColors.textMuted),
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 14),
          Text(
            _erreur!,
            key: const Key('creer-compte-erreur'),
            style: AuryelText.body(fontSize: 13, color: AuryelColors.goldLight),
          ),
        ],
        const SizedBox(height: 8),
        AuthSecondaryLink(
          key: const Key('creer-compte-connexion'),
          label: _emailPris ? 'Me connecter' : 'J’ai déjà un compte',
          onTap: () => ouvrirConnexionDepuisInvite(context),
        ),
      ],
    ),
  );
}
