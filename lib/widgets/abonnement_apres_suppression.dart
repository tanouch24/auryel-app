import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/legal_link_launcher.dart';
import '../theme/auryel_theme.dart';

/// J6 (30/11/2026) : supprimer son compte Auryel n'arrête PAS un abonnement
/// pris par l'App Store ou Google Play : le magasin continue de prélever.
/// On le dit avant la suppression, avec le lien de gestion du magasin.
/// Rien sur le web (paiement Stripe, géré par le serveur).
class AbonnementApresSuppression extends StatelessWidget {
  const AbonnementApresSuppression({super.key, this.launcher});

  final LegalLinkLauncher? launcher;

  static const appleUrl = 'https://apps.apple.com/account/subscriptions';
  static const googleUrl =
      'https://play.google.com/store/account/subscriptions';

  /// Magasin de l'appareil, ou `null` (web, autres plateformes).
  static ({String nom, String url})? get magasin {
    if (kIsWeb) return null;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => (nom: 'l’App Store', url: appleUrl),
      TargetPlatform.android => (nom: 'Google Play', url: googleUrl),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final m = magasin;
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Si tu as un abonnement Premium pris sur ${m.nom}, supprimer ton '
            'compte ne l’arrête pas : ${m.nom} continuera de te prélever. '
            'Résilie-le d’abord dans tes abonnements.',
            style: AuryelText.body(
              fontSize: 13.5,
              color: AuryelColors.textCream,
            ),
          ),
          TextButton(
            key: const Key('gerer-abonnement-magasin'),
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => (launcher ?? defaultLegalLinkLauncher).open(m.url),
            child: Text(
              'Gérer mes abonnements',
              style: AuryelText.body(
                fontWeight: FontWeight.w600,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
