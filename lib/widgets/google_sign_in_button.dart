import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/api_client.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';

/// Bouton « Continuer avec Google » + séparateur « ou ».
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
  bool _busy = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return;
    auth.googleConfig().then((config) {
      if (mounted && config.available) setState(() => _available = true);
    });
  }

  void _setBusy(bool value) {
    if (!mounted) return;
    setState(() => _busy = value);
    widget.onBusyChanged?.call(value);
  }

  Future<void> _tap() async {
    if (_busy || !widget.enabled) return;
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return;
    _setBusy(true);
    try {
      final outcome = await auth.signInWithGoogle();
      if (outcome == GoogleSignInOutcome.cancelled) {
        _setBusy(false);
        return;
      }
      await widget.onSignedIn(outcome);
      _setBusy(false);
    } on ApiException catch (e) {
      _setBusy(false);
      widget.onError(googleErrorMessage(e));
    } on ApiNetworkException {
      _setBusy(false);
      widget.onError('Connexion impossible. Vérifie ta connexion et réessaie.');
    } catch (_) {
      _setBusy(false);
      widget.onError('La connexion avec Google n’a pas abouti. Réessaie.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
    final active = widget.enabled && !_busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
