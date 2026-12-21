import 'package:flutter/material.dart';

import 'legal_document_screen.dart';

/// « Comment ça marche » (audit des 54 applis, 21/12/2026, priorité 4) : une
/// page courte qui dit en clair ce qui est compté, ce qui est gratuit, ce
/// qu'Auryel ne collecte pas et comment arrêter. Uniquement des faits
/// vérifiés dans l'appli ; aucune promesse sur l'IA (décision du 11/11/2026 :
/// l'information est dans les CGU).
const String kCommentCaMarcheTitre = 'Comment ça marche';

const String kCommentCaMarcheTexte = '''
CE QUE TU PAIES

Pas de minute qui tourne. Tu paies en réponses : 3 réponses offertes pour commencer, puis Premium (100 réponses par mois) ou une consultation à l’unité. Le prix est affiché avant chaque achat, dans la fenêtre de ton store.

POUR ARRÊTER

Tu peux résilier Premium à tout moment depuis les abonnements de ton store (Google Play ou App Store), en deux touches. Tu gardes l’accès jusqu’à la fin de la période payée.

CE QUI RESTE GRATUIT

Ta pensée du jour, la carte du jour, la méditation et les jeux restent gratuits.

CE QU’AURYEL NE PREND PAS

Ni ta position précise, ni tes contacts. Aucune publicité dans l’appli.

QUAND ÇA VA MAL

Si tu écris que tu vas mal, le guide te donne les numéros d’aide : 3114 (prévention du suicide), 112 (urgences).

À SAVOIR

Auryel est un service de divertissement. Il ne prédit rien avec certitude et ne remplace aucun professionnel.
''';

class CommentCaMarcheScreen extends StatelessWidget {
  const CommentCaMarcheScreen({super.key});

  @override
  Widget build(BuildContext context) => const LegalDocumentScreen(
    title: kCommentCaMarcheTitre,
    body: kCommentCaMarcheTexte,
  );
}
