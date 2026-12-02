// Abonnements iPhone relus au démarrage (02/12/2026, audit H5).
//
// Sur Android, l'abonnement en cours est renvoyé au serveur à chaque
// ouverture (renouvellement pris en compte tout de suite). Sur iPhone, rien
// ne le faisait : un renouvellement pouvait n'être vu qu'au contrôle suivant
// du serveur. On lit ici la dernière transaction Apple de chaque abonnement
// (StoreKit 2, `Transaction.all`) pour la renvoyer au serveur en silence.

import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart'
    show SK2Transaction;

/// Dernière transaction connue d'un abonnement iPhone.
typedef TransactionAbonnement = ({String productId, String transactionId});

/// Lit les dernières transactions d'abonnement iPhone (une par produit).
typedef AppleSubscriptionReader = Future<List<TransactionAbonnement>> Function(
  Set<String> produits,
);

/// Garde, pour chaque produit demandé, la transaction la plus récente
/// (date d'achat la plus grande). Les dates sont en millisecondes (texte).
List<TransactionAbonnement> dernieresTransactions(
  Iterable<({String id, String productId, String purchaseDate})> transactions,
  Set<String> produits,
) {
  final meilleures = <String, ({String id, int date})>{};
  for (final t in transactions) {
    if (!produits.contains(t.productId) || t.id.isEmpty) continue;
    final date = int.tryParse(t.purchaseDate) ?? 0;
    final actuelle = meilleures[t.productId];
    if (actuelle == null || date > actuelle.date) {
      meilleures[t.productId] = (id: t.id, date: date);
    }
  }
  return [
    for (final e in meilleures.entries)
      (productId: e.key, transactionId: e.value.id),
  ];
}

/// Lecture réelle chez Apple. Toute panne donne une liste vide (rien n'est
/// renvoyé au serveur, l'appli se comporte comme avant).
Future<List<TransactionAbonnement>> lireAbonnementsApple(
  Set<String> produits,
) async {
  try {
    final toutes = await SK2Transaction.transactions().timeout(
      const Duration(seconds: 8),
    );
    return dernieresTransactions([
      for (final t in toutes)
        (id: t.id, productId: t.productId, purchaseDate: t.purchaseDate),
    ], produits);
  } catch (_) {
    return const [];
  }
}
