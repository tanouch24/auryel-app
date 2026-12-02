// « Ton compte aujourd'hui » (19/11/2026, demande de Nathanyel) : ce qu'il
// reste, en un coup d'œil, sur l'Accueil et dans Mon jour. Réponses du coach
// (jamais d'heures), Oui / Non, carte du jour, avis de recherche gratuit,
// tirages. Chaque ligne ouvre le bon onglet.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/avis_compte_api.dart';
import '../config/app_mode.dart';
import '../data/heure_paris.dart';
import '../data/tirages_du_jour.dart';
import '../screens/yes_no_screen.dart'
    show YesNoQuota, YesNoScreen, kYesNoParJour;
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import 'achat_tirage.dart' show prixTirage;
import 'main_nav_scope.dart';
import '../screens/avis_de_recherche_screen.dart';
import 'tuiles_animees.dart';
import '../screens/carte_du_jour_screen.dart';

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
    this.chargement = false,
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

  /// Solde pas encore reçu du serveur : on n'affiche pas « 0 » (B16).
  final bool chargement;

  String get valeurReponses {
    if (chargement) return '…';
    if (reponses <= 0) return '0';
    if (premium) return '$reponses ce mois-ci';
    if (reponsesOffertes) {
      return reponses > 1 ? '$reponses offertes' : '1 offerte';
    }
    return '$reponses';
  }

  String get valeurOuiNon {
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

class _TonCompteCarteState extends State<TonCompteCarte>
    with WidgetsBindingObserver {
  bool _carteFaite = false;
  int _ouiNonFaits = 0;
  AvisStatut? _avis;
  int? _ongletPrecedent;
  Timer? _minuit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TiragesDuJour.changements.addListener(_surChangement);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_charger());
    });
    _programmerMinuit();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TiragesDuJour.changements.removeListener(_surChangement);
    _minuit?.cancel();
    super.dispose();
  }

  /// B14 : une carte du jour ou un Oui/Non lancé d'ailleurs (tuiles de
  /// l'Accueil) relit le bloc.
  void _surChangement() {
    if (mounted) unawaited(_charger());
  }

  /// B15 : à minuit (heure de Paris), le bloc repart à zéro même si
  /// l'appli reste ouverte.
  void _programmerMinuit() {
    _minuit?.cancel();
    _minuit = Timer(avantMinuitParis() + const Duration(seconds: 2), () {
      if (!mounted) return;
      unawaited(_charger());
      _programmerMinuit();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_charger());
      _programmerMinuit();
    }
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

  /// C35 : questions Oui/Non restantes selon le serveur (`null` si le
  /// serveur ne répond pas : on garde le compte du téléphone).
  Future<int?> _ouiNonRestantsServeur() async {
    if (widget.avisLoader != null) return null; // tests : pas de réseau
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null || !auth.isSignedIn) return null;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return null;
      return (await api.ouiNonStatut(token)).restantes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _charger() async {
    final resultats = await Future.wait<Object?>([
      TiragesDuJour.fait(TiragesDuJour.carteDuJour),
      YesNoQuota.faitesAujourdhui(),
      _statutAvis(),
      _ouiNonRestantsServeur(),
    ]);
    if (!mounted) return;
    final serveur = resultats[3] as int?;
    setState(() {
      _carteFaite = resultats[0]! as bool;
      _ouiNonFaits = serveur != null
          ? (kYesNoParJour - serveur).clamp(0, kYesNoParJour)
          : resultats[1]! as int;
      _avis = resultats[2] as AvisStatut?;
    });
  }

  void _aller(int onglet) => MainNavScope.maybeOf(context)?.goToTab(onglet);

  /// 19/11/2026 (Nathanyel) : chaque case lance l'expérience elle-même.
  Future<void> _ouvrirEcran(Widget ecran) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ecran));
    if (!mounted) return;
    unawaited(ConsultationScope.maybeOf(context)?.refresh());
    unawaited(_charger());
  }

  void _ouiNon() => unawaited(_ouvrirEcran(const YesNoScreen()));

  /// C37 : une fois tirée, la case rouvre la carte du jour (jamais l'onglet
  /// payant).
  void _carte() => unawaited(_ouvrirEcran(const CarteDuJourScreen()));

  void _avisDeRecherche() =>
      unawaited(_ouvrirEcran(const AvisDeRechercheScreen()));

  @override
  Widget build(BuildContext context) {
    final consultation = ConsultationScope.maybeOf(context);
    final temps = consultation?.time;
    final premium = consultation?.quota?.isPremium ?? false;
    final detresse = consultation?.distress ?? false;
    final enCompte = consultation?.repliesDisplayed ?? 0;
    // B16 : rien reçu du serveur pour l'instant.
    final chargement =
        consultation != null &&
        consultation.time == null &&
        consultation.quota == null;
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
      chargement: chargement,
    );
    // B16 : plus de réponses -> la case mène aux formules (Premium ou
    // achat), jamais en détresse.
    final plusDeReponses = !chargement && etat.reponses <= 0 && !detresse;
    final ouvrirReponses = plusDeReponses
        ? () => _aller(kTabTarifs)
        : () => _aller(kTabConsultation);
    final prix = prixTirage(context);
    final p = widget.prefixe;
    final lignes = <_Ligne>[
      _Ligne(
        cle: '$p-reponses',
        libelle: coachText('Réponses de ton guide'),
        valeur: plusDeReponses ? '0 · Recharger' : etat.valeurReponses,
        onTap: ouvrirReponses,
      ),
      if (tirageVisible('oui_non'))
        _Ligne(
          cle: '$p-oui-non',
          libelle: 'Questions Oui / Non aujourd’hui',
          valeur: etat.valeurOuiNon,
          onTap: _ouiNon,
        ),
      _Ligne(
        cle: '$p-carte',
        libelle: 'Carte du jour',
        valeur: etat.valeurCarte,
        onTap: _carte,
      ),
      if (etat.avisGratuit)
        _Ligne(
          cle: '$p-avis',
          libelle: 'Avis de recherche',
          valeur: '1 gratuit',
          onTap: _avisDeRecherche,
        ),
      _Ligne(
        cle: '$p-tirages',
        libelle: premium
            ? pourIphone(
                'Tirages écrits par ton guide',
                'Expériences écrites par ton coach',
              )
            : pourIphone('Tirages disponibles', 'Expériences disponibles'),
        valeur: !premium && etat.tirages <= 0 && prix != null
            ? '$prix l’un'
            : etat.valeurTirages,
        onTap: () => _aller(kTabExplorer),
      ),
    ];
    if (widget.compact) {
      // C36 : Premium a aussi 1 question par jour.
      final ouiNonDispo = etat.ouiNonFaits < kYesNoParJour;
      final cases = <(String, String, String, VoidCallback, bool)>[
        (
          '$p-reponses',
          chargement
              ? '…'
              : (premium ? '${etat.reponses}' : etat.valeurReponses),
          plusDeReponses ? 'Recharger' : 'Réponses',
          ouvrirReponses,
          !chargement && etat.reponses > 0,
        ),
        if (tirageVisible('oui_non'))
          ('$p-oui-non', etat.valeurOuiNon, 'Oui / Non', _ouiNon, ouiNonDispo),
        ('$p-carte', etat.valeurCarte, 'Ta carte', _carte, !etat.carteFaite),
        if (etat.avisGratuit)
          ('$p-avis', '1 gratuit', 'Avis', _avisDeRecherche, true)
        else
          (
            '$p-tirages',
            premium
                ? '1 par jour'
                : etat.tirages > 0
                ? (etat.tirages > 1 ? '${etat.tirages} tirages' : '1 tirage')
                // C38 : sans tirage, le prix du magasin plutôt que « 0 ».
                : (prix ?? 'Tirages'),
            premium
                ? 'Par tirage'
                : etat.tirages > 0
                ? 'Disponible'
                : (prix != null ? 'Le tirage' : 'À l’unité'),
            () => _aller(kTabExplorer),
            premium || etat.tirages > 0,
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
          const SizedBox(height: 14),
          Row(
            key: Key('$p-droits'),
            children: [
              for (var i = 0; i < cases.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Stack(
                    clipBehavior: Clip.none,
                    // La case prend toute la largeur (écran large, web).
                    fit: StackFit.passthrough,
                    children: [
                      Material(
                        color: AuryelColors.glassSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: cases[i].$5
                                ? AuryelColors.goldLight.withValues(alpha: 0.7)
                                : AuryelColors.hairlineGold,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key(cases[i].$1),
                          onTap: cases[i].$4,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(4, 7, 4, 9),
                            child: Column(
                              children: [
                                // 02/12/2026 (capture iPhone) : la pastille
                                // est dans la case, plus à cheval sur le bord.
                                SizedBox(
                                  height: 16,
                                  child: cases[i].$5
                                      ? const Center(child: PastilleDispo())
                                      : null,
                                ),
                                const SizedBox(height: 3),
                                // C40 : sur petit écran, le texte rétrécit au lieu d'être coupé.
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    cases[i].$2,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    style: AuryelText.body(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AuryelColors.goldLight,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                // C40 : sur petit écran, le texte rétrécit au lieu d'être coupé.
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    cases[i].$3,
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    style: AuryelText.body(
                                      fontSize: 11,
                                      color: AuryelColors.textMuted,
                                    ),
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
              ],
            ],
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
