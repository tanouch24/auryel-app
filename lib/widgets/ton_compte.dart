// « Ton compte aujourd'hui » (19/11/2026, demande de Nathanyel) : ce qu'il
// reste, en un coup d'œil, sur l'Accueil et dans Mon jour. Réponses du coach
// (jamais d'heures), Oui / Non, carte du jour, avis de recherche gratuit,
// tirages. Chaque ligne ouvre le bon onglet.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/avis_compte_api.dart';
import '../config/app_mode.dart';
import '../data/tirages_du_jour.dart';
import '../screens/yes_no_screen.dart' show YesNoQuota, kYesNoParJour;
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'main_nav_scope.dart';

/// Ce que montre le bloc, calculé sans widget (testé seul).
class TonCompteEtat {
  const TonCompteEtat({
    required this.premium,
    required this.reponses,
    required this.reponsesOffertes,
    required this.tirages,
    required this.ouiNonFaits,
    required this.carteFaite,
    required this.avisGratuit,
  });

  final bool premium;

  /// Réponses à afficher (ancien temps converti compris).
  final int reponses;

  /// Toutes les réponses restantes sont les réponses offertes.
  final bool reponsesOffertes;
  final int tirages;
  final int ouiNonFaits;
  final bool carteFaite;
  final bool avisGratuit;

  String get valeurReponses {
    if (reponses <= 0) return '0';
    if (premium) return '$reponses ce mois-ci';
    if (reponsesOffertes) {
      return reponses > 1 ? '$reponses offertes' : '1 offerte';
    }
    return '$reponses';
  }

  String get valeurOuiNon {
    if (premium) return 'Sans limite';
    final restants = (kYesNoParJour - ouiNonFaits).clamp(0, kYesNoParJour);
    return '$restants sur $kYesNoParJour';
  }

  String get valeurTirages => premium ? '1 par jour chacun' : '$tirages';

  String get valeurCarte => carteFaite ? 'Tirée' : 'À tirer';
}

class TonCompteCarte extends StatefulWidget {
  const TonCompteCarte({
    super.key,
    required this.prefixe,
    required this.onglet,
    this.titre = 'TON COMPTE AUJOURD’HUI',
    this.avisLoader,
    this.compact = false,
  });

  /// Accueil : une rangée de 4 cases (l'Accueil tient sans défiler).
  final bool compact;

  /// Préfixe des clés de test (« home-compte », « mon-jour »).
  final String prefixe;

  /// Onglet qui affiche le bloc : au retour sur cet onglet, on relit.
  final int onglet;
  final String titre;

  /// Tests : statut de l'avis de recherche.
  final Future<AvisStatut?> Function()? avisLoader;

  @override
  State<TonCompteCarte> createState() => _TonCompteCarteState();
}

class _TonCompteCarteState extends State<TonCompteCarte> {
  bool _carteFaite = false;
  int _ouiNonFaits = 0;
  AvisStatut? _avis;
  int? _ongletPrecedent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_charger());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onglet = MainNavScope.maybeOf(context)?.currentIndex;
    final retour =
        onglet == widget.onglet &&
        _ongletPrecedent != null &&
        _ongletPrecedent != widget.onglet;
    _ongletPrecedent = onglet;
    if (retour) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_charger());
      });
    }
  }

  Future<AvisStatut?> _statutAvis() async {
    final injecte = widget.avisLoader;
    if (injecte != null) return injecte();
    final auth = AuthScope.maybeOf(context);
    final api = auth?.avisCompteApi;
    if (auth == null || api == null || !auth.isSignedIn) return null;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return null;
      return await api.statut(bearer: token);
    } catch (_) {
      return null;
    }
  }

  Future<void> _charger() async {
    final resultats = await Future.wait<Object?>([
      TiragesDuJour.fait(TiragesDuJour.carteDuJour),
      YesNoQuota.faitesAujourdhui(),
      _statutAvis(),
    ]);
    if (!mounted) return;
    setState(() {
      _carteFaite = resultats[0]! as bool;
      _ouiNonFaits = resultats[1]! as int;
      _avis = resultats[2] as AvisStatut?;
    });
  }

  void _aller(int onglet) => MainNavScope.maybeOf(context)?.goToTab(onglet);

  @override
  Widget build(BuildContext context) {
    final consultation = ConsultationScope.maybeOf(context);
    final temps = consultation?.time;
    final premium = consultation?.quota?.isPremium ?? false;
    final detresse = consultation?.distress ?? false;
    final enCompte = consultation?.repliesDisplayed ?? 0;
    // Bienvenue pas encore ouverte : les 3 réponses offertes ne sont pas
    // encore créditées sur le compte.
    final bienvenue =
        enCompte == 0 && consultation?.quota?.firstFreeAvailable == true;
    final etat = TonCompteEtat(
      premium: premium,
      reponses: bienvenue ? 3 : enCompte,
      reponsesOffertes:
          bienvenue ||
          ((temps?.repliesFree ?? 0) > 0 &&
              (temps?.repliesPremium ?? 0) + (temps?.repliesPurchased ?? 0) ==
                  0 &&
              (temps?.totalRemainingSeconds ?? 0) == 0),
      tirages: temps?.tirageCredits ?? 0,
      ouiNonFaits: _ouiNonFaits,
      carteFaite: _carteFaite,
      avisGratuit: _avis?.actif == true && _avis?.gratuit == true,
    );
    final p = widget.prefixe;
    final lignes = <_Ligne>[
      _Ligne(
        cle: '$p-reponses',
        libelle: coachText('Réponses de ton guide'),
        valeur: etat.valeurReponses,
        onTap: () => _aller(kTabConsultation),
      ),
      if (tirageVisible('oui_non'))
        _Ligne(
          cle: '$p-oui-non',
          libelle: 'Questions Oui / Non aujourd’hui',
          valeur: etat.valeurOuiNon,
          onTap: () => _aller(kTabExplorer),
        ),
      _Ligne(
        cle: '$p-carte',
        libelle: 'Carte du jour',
        valeur: etat.valeurCarte,
        onTap: () => _aller(kTabExplorer),
      ),
      if (etat.avisGratuit)
        _Ligne(
          cle: '$p-avis',
          libelle: 'Avis de recherche',
          valeur: '1 gratuit',
          onTap: () => _aller(kTabExplorer),
        ),
      _Ligne(
        cle: '$p-tirages',
        libelle: premium
            ? coachText('Tirages écrits par ton guide')
            : 'Tirages disponibles',
        valeur: etat.valeurTirages,
        onTap: () => _aller(kTabExplorer),
      ),
    ];
    if (widget.compact) {
      final cases = <(String, String, String, int)>[
        (
          '$p-reponses',
          premium ? '${etat.reponses}' : etat.valeurReponses,
          'Réponses',
          kTabConsultation,
        ),
        if (tirageVisible('oui_non'))
          ('$p-oui-non', etat.valeurOuiNon, 'Oui / Non', kTabExplorer),
        ('$p-carte', etat.valeurCarte, 'Ta carte', kTabExplorer),
        if (etat.avisGratuit)
          ('$p-avis', '1 gratuit', 'Avis de recherche', kTabExplorer)
        else
          (
            '$p-tirages',
            premium
                ? '1 par jour'
                : (etat.tirages > 1
                      ? '${etat.tirages} tirages'
                      : '${etat.tirages} tirage'),
            premium ? 'Par tirage' : 'Disponible',
            kTabExplorer,
          ),
      ];
      return Column(
        key: Key('$p-ton-compte'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            premium ? 'TON COMPTE · PREMIUM ACTIF' : widget.titre,
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10.5, letterSpacing: 2.4),
          ),
          const SizedBox(height: 8),
          Container(
            key: Key('$p-droits'),
            decoration: BoxDecoration(
              color: AuryelColors.glassSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Row(
                children: [
                  for (final (cle, valeur, libelle, onglet) in cases)
                    Expanded(
                      child: InkWell(
                        key: Key(cle),
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _aller(onglet),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 10,
                            horizontal: 4,
                          ),
                          child: Column(
                            children: [
                              Text(
                                valeur,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AuryelText.body(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AuryelColors.goldLight,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                libelle,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AuryelText.body(
                                  fontSize: 11,
                                  color: AuryelColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      key: Key('$p-ton-compte'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          premium ? 'TON COMPTE · PREMIUM ACTIF' : widget.titre,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10.5, letterSpacing: 2.4),
        ),
        const SizedBox(height: 8),
        Container(
          key: Key('$p-droits'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          decoration: BoxDecoration(
            color: AuryelColors.glassSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < lignes.length; i++)
                  lignes[i].avecDerniere(i == lignes.length - 1),
                if (!premium && !detresse)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, bottom: 4),
                    child: TextButton(
                      key: Key('$p-formules'),
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => _aller(kTabTarifs),
                      child: Text(
                        'Voir les formules →',
                        style: AuryelText.body(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.cle,
    required this.libelle,
    required this.valeur,
    required this.onTap,
    this.derniere = false,
  });

  final String cle;
  final String libelle;
  final String valeur;
  final VoidCallback onTap;
  final bool derniere;

  _Ligne avecDerniere(bool d) => _Ligne(
    cle: cle,
    libelle: libelle,
    valeur: valeur,
    onTap: onTap,
    derniere: d,
  );

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key(cle),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: derniere
            ? null
            : const Border(bottom: BorderSide(color: AuryelColors.glassBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
          Text(
            valeur,
            style: AuryelText.body(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(width: 6),
          const PhosphorIcon(
            PhosphorIconsRegular.caretRight,
            size: 14,
            color: AuryelColors.textMuted,
          ),
        ],
      ),
    ),
  );
}
