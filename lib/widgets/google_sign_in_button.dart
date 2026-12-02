import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/api_client.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';

/// Boutons « Se connecter avec Apple » (iPhone seulement, règle App Store
/// 4.8) et « Continuer avec Google » + séparateur « ou ».
///
/// Invisible tant que le serveur n'annonce pas la connexion Google
/// (`GET /api/app/auth/google/config` -> available=true) : rien ne casse tant
/// que le fondateur n'a pas configuré Google Cloud + la variable Railway.
///
/// Gère l'appel complet ([AuthController.signInWithGoogle]) et rend la main
/// via [onSignedIn] (nouveau compte ou compte existant). Les erreurs sont
/// traduites en français simple pour [onError] ; une annulation ne fait rien.
class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({
    super.key,
    required this.onSignedIn,
    required this.onError,
    this.enabled = true,
    this.onBusyChanged,
  });

  final Future<void> Function(GoogleSignInOutcome outcome) onSignedIn;
  final void Function(String message) onError;
  final bool enabled;
  final ValueChanged<bool>? onBusyChanged;

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _available = false;
  bool _appleAvailable = false;
  bool _busy = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return;
    if (auth.appleSignInAvailable) {
      auth.appleConfigAvailable().then((ok) {
        if (mounted && ok) setState(() => _appleAvailable = true);
      });
    }
    auth.googleConfig().then((config) {
      if (mounted && config.available) setState(() => _available = true);
    });
  }

  void _setBusy(bool value) {
    if (!mounted) return;
    setState(() => _busy = value);
    widget.onBusyChanged?.call(value);
  }

  Future<void> _tap() => _run(
    (auth) => auth.signInWithGoogle(),
    googleErrorMessage,
    'La connexion avec Google n’a pas abouti. Réessaie.',
  );

  Future<void> _tapApple() => _run(
    (auth) => auth.signInWithApple(),
    appleErrorMessage,
    'La connexion avec Apple n’a pas abouti. Réessaie.',
  );

  Future<void> _run(
    Future<GoogleSignInOutcome> Function(AuthController auth) signIn,
    String Function(ApiException e) message,
    String fallback,
  ) async {
    if (_busy || !widget.enabled) return;
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return;
    // Pris avant l'appel : l'écran peut être remplacé après la connexion.
    final messenger = ScaffoldMessenger.maybeOf(context);
    _setBusy(true);
    try {
      final outcome = await signIn(auth);
      if (outcome == GoogleSignInOutcome.cancelled) {
        _setBusy(false);
        return;
      }
      await widget.onSignedIn(outcome);
      _setBusy(false);
      _announceGuestLeftBehind(auth, messenger);
    } on ApiException catch (e) {
      _setBusy(false);
      widget.onError(message(e));
    } on ApiNetworkException {
      _setBusy(false);
      widget.onError('Connexion impossible. Vérifie ta connexion et réessaie.');
    } catch (_) {
      _setBusy(false);
      widget.onError(fallback);
    }
  }

  /// J4 : connexion Google / Apple faite depuis le compte sans compte, sans
  /// rattachement confirmé par le serveur -> on le dit, sans inventer.
  void _announceGuestLeftBehind(
    AuthController auth,
    ScaffoldMessengerState? messenger,
  ) {
    if (!auth.guestLeftBehind) return;
    auth.guestLeftBehind = false;
    messenger?.showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 8),
        content: Text(
          'Ton nouveau compte est prêt. Tes échanges faits sans compte '
          'n’y ont pas été rattachés : ils restent sur le compte sans '
          'compte de ce téléphone.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_available && !_appleAvailable) return const SizedBox.shrink();
    final active = widget.enabled && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_appleAvailable) ...[
          SizedBox(
            height: 52,
            child: ElevatedButton(
              key: const Key('apple-sign-in'),
              onPressed: active ? _tapApple : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.6),
                disabledForegroundColor: Colors.black54,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.apple, size: 22, color: Colors.black),
                  const SizedBox(width: 10),
                  Text(
                    'Se connecter avec Apple',
                    style: AuryelText.body(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_available) const SizedBox(height: 12),
        ],
        if (_available)
          SizedBox(
            height: 52,
            child: OutlinedButton(
              key: const Key('google-sign-in'),
              onPressed: active ? _tap : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: AuryelColors.textCream,
                side: BorderSide(color: AuryelColors.warmBorder),
                shape: const StadiumBorder(),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AuryelColors.gold,
                      ),
                    )
                  else
                    PhosphorIcon(
                      PhosphorIconsRegular.googleLogo,
                      size: 20,
                      color: AuryelColors.goldLight,
                    ),
                  const SizedBox(width: 12),
                  Text(
                    'Continuer avec Google',
                    style: AuryelText.body(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AuryelColors.textCream,
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: Divider(color: AuryelColors.warmBorder)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'ou avec ton e-mail',
                style: AuryelText.body(
                  fontSize: 12,
                  color: AuryelColors.textMuted,
                ),
              ),
            ),
            Expanded(child: Divider(color: AuryelColors.warmBorder)),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Messages simples, sans jargon, pour les refus serveur.
String googleErrorMessage(ApiException e) {
  if (e.statusCode == 409 && e.code == 'account_unavailable') {
    return 'Ce compte n’est plus disponible.';
  }
  if (e.statusCode == 401 && e.code == 'google_email_unverified') {
    return 'Ton adresse Google n’est pas vérifiée. Utilise ton e-mail.';
  }
  if (e.statusCode == 429) {
    return 'Trop de tentatives. Patiente quelques minutes avant de réessayer.';
  }
  if (e.statusCode == 503) {
    return 'Connexion Google indisponible pour le moment. Utilise ton e-mail.';
  }
  return 'La connexion avec Google n’a pas abouti. Réessaie.';
}

/// Messages simples pour les refus serveur de la connexion Apple.
String appleErrorMessage(ApiException e) {
  if (e.statusCode == 404) {
    return 'La connexion avec Apple arrive bientôt, utilise ton e-mail pour '
        'l’instant.';
  }
  if (e.statusCode == 409 && e.code == 'account_unavailable') {
    return 'Ce compte n’est plus disponible.';
  }
  if (e.statusCode == 409 && e.code == 'account_exists_password') {
    return 'Un compte existe déjà avec cette adresse : connecte-toi avec ton '
        'e-mail et ton mot de passe.';
  }
  if (e.statusCode == 401 && e.code == 'apple_email_unverified') {
    return 'Ton adresse Apple n’est pas vérifiée. Utilise ton e-mail.';
  }
  if (e.statusCode == 401 && e.code == 'apple_email_missing') {
    return 'Apple n’a pas transmis ton adresse e-mail. Utilise ton e-mail '
        'pour te connecter.';
  }
  if (e.statusCode == 401 && e.code == 'invalid_apple_token') {
    return 'La connexion avec Apple n’a pas pu être vérifiée. Réessaie.';
  }
  if (e.statusCode == 429) {
    return 'Trop de tentatives. Patiente quelques minutes avant de réessayer.';
  }
  if (e.statusCode == 503) {
    return 'Connexion Apple indisponible pour le moment. Utilise ton e-mail.';
  }
  return 'La connexion avec Apple n’a pas abouti. Réessaie.';
}
