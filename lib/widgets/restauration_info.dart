// Retour de « Restaurer mes achats » (02/12/2026, audit) : le magasin ne
// répond rien quand il n'y a aucun achat ; on l'écrit clairement au lieu de
// laisser la personne sans réponse.

import 'package:flutter/material.dart';

import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';

/// Achat déjà rattaché à un autre compte Auryel (409 account_mismatch,
/// audit H7).
const String kMessageAchatAutreCompte =
    'Cet achat est déjà rattaché à un autre compte Auryel. Connecte-toi à '
    'ce compte pour en profiter.';

/// Message d'échec définitif d'une vérification, selon le code serveur.
String messageAchatNonValide(String? errorCode) =>
    errorCode == 'account_mismatch'
    ? kMessageAchatAutreCompte
    : 'Ton achat n’a pas pu être validé. Contacte le support si le '
          'problème persiste.';

/// Ligne discrète sous « Restaurer mes achats ».
class RestaurationInfo extends StatelessWidget {
  const RestaurationInfo({super.key, required this.controller});

  final PurchaseController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final String texte;
        if (c.restaurationEnCours) {
          texte = 'Recherche de tes achats…';
        } else if (c.rienARestaurer) {
          texte = 'Aucun achat à restaurer.';
        } else {
          return const SizedBox.shrink();
        }
        return Padding(
          key: const Key('restauration-info'),
          padding: const EdgeInsets.only(top: 4, bottom: 4),
          child: Text(
            texte,
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
        );
      },
    );
  }
}
