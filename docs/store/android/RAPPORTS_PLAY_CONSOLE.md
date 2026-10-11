# Lectures approfondies : produits à créer dans la Play Console

État au 11/10/2026. À faire par Nathanyel. Claude n'a rien créé dans la console.

## Où les créer

Play Console > Auryel > Monétiser > Produits > **Produits intégrés**
(et non « Abonnements »). Type : **consommable**. L'app consomme chaque achat
une fois le serveur d'accord, donc la même lecture peut être rachetée plus tard
(une nouvelle année, un autre proche).

Les identifiants doivent être recopiés **exactement**. L'app et le serveur
les attendent tels quels.

| ID produit | Nom (FR) | Prix suggéré | Statut |
|---|---|---|---|
| `auryel_report_year` | Ton année à venir | 5,99 € | à créer puis activer |
| `auryel_report_couple` | Lecture de couple | 4,99 € | à créer puis activer |

Les prix sont à confirmer par Nathanyel. L'app ne contient **aucun prix** :
elle affiche celui que renvoie Google Play, avec la devise du pays de
l'utilisateur. Tant qu'un produit n'est pas actif, son bouton affiche
« Bientôt disponible » et l'achat est impossible.

Pas de prix barré ni de compte à rebours sur ces lectures.

## Fiches (copier-coller)

### `auryel_report_year`

- **Nom** (55 caractères max) : `Ton année à venir`
- **Description** (200 caractères max) :
  `Ton guide lit tes 12 prochains mois : amour, travail, argent, énergie, tes mois clés et ses conseils. Une lecture écrite pour toi, à garder dans l'app.`

### `auryel_report_couple`

- **Nom** : `Lecture de couple`
- **Description** :
  `Ton guide lit le lien entre toi et un proche : votre dynamique, vos forces, vos frictions et des conseils concrets. Une lecture écrite pour toi, à garder.`

## Ce qui se passe après l'achat

1. L'app envoie la preuve d'achat au serveur (`POST /api/app/readings/purchase`).
2. Le serveur vérifie l'achat auprès de Google, l'enregistre **une seule fois**
   (table `mobile_purchases`, avec 0 seconde de temps créditée) et crée la
   lecture (table `app_readings`).
3. L'app consomme l'achat, puis demande la rédaction
   (`POST /api/app/readings/<id>/generate`). Si la rédaction échoue, la lecture
   reste payée et l'utilisateur relance sans payer une seconde fois.
4. La lecture reste dans **Profil > Mes lectures** et dans **Explorer >
   Lectures approfondies > Mes lectures**.

## Points à vérifier avant d'ouvrir la vente

- **Sécurité des données** (Play Console) : rien de nouveau à cocher. Le
  contenu généré par l'app et l'historique des achats sont déjà déclarés.
  Vérifier quand même que « Historique des achats » est bien coché dans
  `DATA_SAFETY_PLAY_CONSOLE.md`.
- **Serveur** : déployer la branche serveur `lot/rapports` (migration 059
  `app_readings`) **avant** de publier l'app qui affiche l'entrée.
- **Test** : faire un achat avec un compte testeur de licence (Play Console >
  Paramètres > Test des licences). Le paiement n'est pas réellement débité.
- **iOS** (plus tard) : créer les mêmes IDs en « Consommable » dans App Store
  Connect. Le serveur sait déjà vérifier un achat Apple.
- **Détresse** : quand le serveur signale une détresse, l'Explorer masque
  l'entrée et le catalogue ne propose rien. « Mes lectures » reste accessible.
