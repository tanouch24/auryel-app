// Tirage à l'unité (18/11/2026, décision de Nathanyel).
//
// Hors abonnement, chaque tirage écrit par le guide (tarot 3 cartes, boule
// de cristal, rêves, marc de café, main, compatibilité détaillée) utilise
// 1 tirage : acheté au prix du magasin (jamais écrit en dur) ou offert avec
// les consultations. Le serveur décide du crédit.
// Jamais de prix ni de bouton d'achat en détresse.

import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../api/api_client.dart';
import '../api/rewards_api.dart' show ExplorerGenerationStatus;
import '../data/purchase.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import 'explorer_du_jour.dart'
    show titreExperience, ouvrirTarifsDepuisExplorer, messageQuotaExplorer;
import 'gold_button.dart';
import 'icones_gravees.dart';
import '../config/app_mode.dart';

/// Prix d'un tirage tel que le magasin l'affiche, ou `null` tant qu'il ne
/// l'a pas donné (02/12/2026). Jamais de prix de repli écrit en dur : un
/// montant faux (autre devise, autre pays, prix changé dans la console)
/// serait pire qu'un libellé sans montant, et l'achat reste de toute façon
/// impossible tant que le magasin ne répond pas.
String? prixTirage(BuildContext context) {
  final p = PurchaseScope.maybeOf(context)?.packProduct(kTirageProductId);
  final prix = p?.price.trim();
  return (prix == null || prix.isEmpty) ? null : prix;
}

/// Libellé court d'une expérience payante pour un compte gratuit sans
/// tirage : le prix du magasin, sinon « À l’unité ».
String libelleTirageAUnite(BuildContext context) =>
    prixTirage(context) ?? 'À l’unité';

/// Le serveur a refusé la lecture faute de tirage (compte gratuit) : l'écran
/// propose alors l'achat, puis relance avec ce qui a été saisi.
bool estRefusSansTirage(Object error) =>
    error is ApiNoCreditException ||
    (error is ApiException && error.code == 'explorer_premium_required');

/// Avant tout effort (écrire, photographier, choisir des cartes) : demande
/// au serveur si l'expérience peut être faite (02/12/2026).
///
/// - Premium ou tirage disponible : `true`, l'écran s'ouvre directement
///   (jamais de fenêtre d'achat pour un compte Premium ou qui a un tirage).
/// - Premium dont la lecture du jour est faite : un message, `false`.
/// - Compte gratuit sans tirage : la fenêtre d'achat ; `true` si l'achat est
///   validé.
/// - Serveur injoignable : repli sur l'état local ; le serveur tranchera à
///   l'envoi (et l'écran proposera alors l'achat).
Future<bool> verifierAccesExperience(
  BuildContext context, {
  required String experienceType,
}) async {
  final auth = AuthScope.maybeOf(context);
  final rewards = auth?.rewardsApi;
  ExplorerGenerationStatus? statut;
  if (auth != null && rewards != null) {
    try {
      final token = await auth.currentToken();
      if (token != null && token.isNotEmpty) {
        statut = await rewards.getExplorerGenerationStatus(
          bearer: token,
          experienceType: experienceType,
        );
      }
    } catch (_) {
      statut = null;
    }
  }
  if (!context.mounted) return false;
  if (statut != null) {
    // Offerte aujourd'hui et pas encore utilisée : ouverture directe.
    if (statut.canGenerate ||
        (statut.offerteAujourdhui && statut.offreDisponible)) {
      return true;
    }
    if (statut.isPremium || statut.dailyQuotaExhausted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(messageQuotaExplorer(context))),
      );
      return false;
    }
    return ouvrirAchatTirage(context, experienceType: experienceType);
  }
  final premium =
      ConsultationScope.maybeReadOf(context)?.quota?.isPremium ?? false;
  if (premium || tiragesDisponibles(context) > 0) return true;
  return ouvrirAchatTirage(context, experienceType: experienceType);
}

/// Tirages disponibles sur le compte (achetés ou offerts).
int tiragesDisponibles(BuildContext context) =>
    ConsultationScope.maybeOf(context)?.time?.tirageCredits ?? 0;

/// Demande d'ouvrir les Tarifs, faite depuis la fenêtre puis exécutée avec le
/// contexte de l'écran appelant (celui de la fenêtre n'existe plus).
bool _versPremium = false;

/// Fenêtre d'achat d'un tirage (prix du magasin). Renvoie `true` si un tirage est
/// disponible à la fermeture (achat validé par le serveur) : l'appelant peut
/// alors ouvrir ou relancer l'expérience.
Future<bool> ouvrirAchatTirage(
  BuildContext context, {
  required String experienceType,
}) async {
  FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
    'tirage_achat_ouvert',
    properties: {'experience_type': experienceType},
  );
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AchatTirageSheet(experienceType: experienceType),
  );
  if (ok == null && context.mounted && _versPremium) {
    _versPremium = false;
    ouvrirTarifsDepuisExplorer(context, from: 'achat_tirage');
  }
  return ok ?? false;
}

class _AchatTirageSheet extends StatefulWidget {
  const _AchatTirageSheet({required this.experienceType});

  final String experienceType;

  @override
  State<_AchatTirageSheet> createState() => _AchatTirageSheetState();
}

class _AchatTirageSheetState extends State<_AchatTirageSheet> {
  /// Vrai dès que CETTE fenêtre a lancé un achat : seul un crédit obtenu
  /// après ce geste ferme la fenêtre (jamais un état laissé par un autre
  /// écran).
  bool _achatLance = false;
  bool _fermee = false;

  void _fermerSiPret(PurchaseController achats, int credits) {
    if (_fermee || !_achatLance) return;
    final s = achats.extraHourState;
    final fini =
        s == ExtraHourPurchaseState.credited ||
        s == ExtraHourPurchaseState.alreadyCredited;
    if (fini && credits > 0) {
      _fermee = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(true);
      });
    }
  }

  String? _message(ExtraHourPurchaseState s) => switch (s) {
    ExtraHourPurchaseState.purchasing => 'Ouverture du paiement…',
    ExtraHourPurchaseState.pendingStore => 'Achat en attente de confirmation.',
    ExtraHourPurchaseState.verifying => 'Validation de ton achat…',
    ExtraHourPurchaseState.verifyRetryable =>
      'La validation n’a pas abouti. Ton achat est conservé, réessaie.',
    ExtraHourPurchaseState.verifyFatal =>
      'Ton achat n’a pas pu être validé. Contacte le support si besoin.',
    ExtraHourPurchaseState.requiresAuthentication =>
      'Reconnecte-toi pour finaliser ton achat.',
    ExtraHourPurchaseState.storeError =>
      'Une erreur est survenue avec le magasin. Réessaie.',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final achats = PurchaseScope.maybeOf(context);
    final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
    final credits = tiragesDisponibles(context);
    final s = achats?.extraHourState ?? ExtraHourPurchaseState.idle;
    if (achats != null) _fermerSiPret(achats, credits);
    final produit = achats?.packProduct(kTirageProductId);
    final occupe =
        s == ExtraHourPurchaseState.purchasing ||
        s == ExtraHourPurchaseState.pendingStore ||
        s == ExtraHourPurchaseState.verifying;
    final message = _achatLance ? _message(s) : null;
    return Container(
      key: const Key('achat-tirage-sheet'),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      decoration: const BoxDecoration(
        color: AuryelColors.backgroundMid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AuryelColors.hairlineGold,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              titreExperience(widget.experienceType),
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(fontSize: 28),
            ),
            const SizedBox(height: 8),
            if (detresse)
              Text(
                pourIphone(
                  'Ce tirage n’est pas disponible pour le moment.',
                  'Cette expérience n’est pas disponible pour le moment.',
                ),
                key: const Key('achat-tirage-detresse'),
                textAlign: TextAlign.center,
                style: AuryelText.bodySecondary(),
              )
            else ...[
              Text(
                pourIphone(
                  'Ton guide écrit ce tirage pour toi.',
                  'Ton coach écrit cette expérience pour toi.',
                ),
                textAlign: TextAlign.center,
                style: AuryelText.bodySecondary(),
              ),
              // Le prix n'apparaît que lorsque le magasin l'a donné.
              if (prixTirage(context) case final prix?) ...[
                const SizedBox(height: 14),
                Text(
                  prix,
                  key: const Key('achat-tirage-prix'),
                  textAlign: TextAlign.center,
                  style: AuryelText.displaySerif(
                    fontSize: 34,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ] else
                const SizedBox(height: 10),
              const SizedBox(height: 4),
              Text(
                'Achat unique, sans abonnement.',
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 13,
                  color: AuryelColors.textMuted,
                ),
              ),
              const SizedBox(height: 18),
              AuryelGoldButton(
                key: const Key('achat-tirage-acheter'),
                label: occupe
                    ? 'Paiement en cours…'
                    : pourIphone(
                        'Acheter ce tirage',
                        'Acheter cette expérience',
                      ),
                enabled: produit != null && !occupe,
                onTap: (produit == null || occupe)
                    ? () {}
                    : () {
                        setState(() => _achatLance = true);
                        FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
                          'tirage_achat_tap',
                          properties: {
                            'experience_type': widget.experienceType,
                          },
                        );
                        achats!.buyConsumable(kTirageProductId);
                      },
              ),
              if (produit == null) ...[
                const SizedBox(height: 8),
                Text(
                  'Le magasin ne répond pas pour le moment. Réessaie dans '
                  'un instant.',
                  key: const Key('achat-tirage-indisponible'),
                  textAlign: TextAlign.center,
                  style: AuryelText.body(
                    fontSize: 13,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
              if (message != null) ...[
                const SizedBox(height: 10),
                Text(
                  message,
                  key: const Key('achat-tirage-etat'),
                  textAlign: TextAlign.center,
                  style: AuryelText.body(
                    fontSize: 13.5,
                    color: AuryelColors.textCream,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextButton.icon(
                key: const Key('achat-tirage-premium'),
                onPressed: () {
                  _versPremium = true;
                  Navigator.of(context).pop();
                },
                icon: const IconeGravee(
                  IconeAuryel.couronne,
                  taille: 16,
                  couleur: AuryelColors.goldLight,
                ),
                label: Text(
                  pourIphone(
                    'Avec Premium : chaque tirage, une fois par jour',
                    'Avec Premium : chaque expérience, une fois par jour',
                  ),
                  style: AuryelText.body(
                    fontSize: 13.5,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
