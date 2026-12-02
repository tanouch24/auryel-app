import 'dart:async';

import 'package:flutter/material.dart';

import '../analytics/first_party_analytics.dart';
import '../api/avis_compte_api.dart';
import '../data/explorer_experience.dart';
import '../data/tirages_du_jour.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/achat_tirage.dart';
import '../widgets/explorer_du_jour.dart';
import '../widgets/premium_decor.dart';
import 'avis_de_recherche_screen.dart';
import 'chiffre_mystere_screen.dart';
import 'compat_signes_screen.dart';
import 'readings_screen.dart';
import 'yes_no_screen.dart';
import '../config/app_mode.dart';
import 'carte_du_jour_screen.dart';

/// Onglet « Tirages » (ancien Explorer), refait le 18/11/2026 avec
/// Nathanyel :
/// - « Offerts » : ce qui ne passe pas par l'IA (carte du jour, Oui / Non).
/// - « Écrits par ton guide » : tarot 3 cartes, boule de cristal, rêves, marc
///   de café, main, compatibilité. Hors abonnement : 1 tirage chacun
///   (0,99 € ou offert avec les consultations). Premium : chacun une fois
///   par jour.
/// - Un tirage fait quitte l'onglet et revient le lendemain.
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  /// Ordre d'affichage des tirages écrits par le guide.
  static const _order = <String>[
    'tarot',
    'palm',
    'coffee',
    'compatibility',
    'crystal_ball',
    'dreams',
  ];

  bool _carteFaite = false;
  bool _compatFaite = false;
  bool _chiffreFait = false;
  int _ouiNonFaits = 0;

  /// Premium : tirages du guide déjà faits aujourd'hui (serveur).
  final Set<String> _faitsPremium = {};
  bool? _premiumServeur;

  /// Avis de recherche (18/11/2026) : gratuit la 1re fois, puis payant.
  AvisStatut? _avis;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      FirstPartyAnalyticsScope.maybeReadOf(context)?.log('explorer_opened');
      unawaited(_charger());
    });
  }

  Future<void> _charger() async {
    final carte = await TiragesDuJour.fait(TiragesDuJour.carteDuJour);
    final compat = await TiragesDuJour.fait(TiragesDuJour.compatSignes);
    final chiffre = await TiragesDuJour.fait(TiragesDuJour.chiffreMystere);
    final ouiNon = await YesNoQuota.faitesAujourdhui();
    if (!mounted) return;
    setState(() {
      _carteFaite = carte;
      _compatFaite = compat;
      _chiffreFait = chiffre;
      _ouiNonFaits = ouiNon;
    });
    await Future.wait([_chargerPremium(), _chargerAvis()]);
  }

  Future<void> _chargerAvis() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.avisCompteApi;
    if (auth == null || api == null) return;
    final token = await auth.currentToken();
    if (!mounted || token == null || token.isEmpty) return;
    final s = await api.statut(bearer: token);
    if (mounted && s != null) setState(() => _avis = s);
  }

  /// Avis de recherche : gratuit, Premium ou tirage -> ouvert ; sinon,
  /// fenêtre d'achat d'abord.
  Future<void> _ouvrirAvis() async {
    final a = _avis;
    if (a != null &&
        !a.gratuit &&
        !_premium &&
        tiragesDisponibles(context) <= 0) {
      final achete = await ouvrirAchatTirage(
        context,
        experienceType: 'avis_recherche',
      );
      if (!achete || !mounted) return;
    }
    await _ouvrir(const AvisDeRechercheScreen(), 'avis_recherche');
  }

  /// Statut serveur de chaque tirage du guide (Premium : fait aujourd'hui ?).
  Future<void> _chargerPremium() async {
    final auth = AuthScope.maybeOf(context);
    final rewards = auth?.rewardsApi;
    if (auth == null || rewards == null) return;
    final token = await auth.currentToken();
    if (!mounted || token == null || token.isEmpty) return;
    try {
      final statuts = await Future.wait(
        _order.map(
          (type) => rewards.getExplorerGenerationStatus(
            bearer: token,
            experienceType: type,
          ),
        ),
      );
      if (!mounted) return;
      setState(() {
        _premiumServeur = statuts.any((s) => s.isPremium);
        _faitsPremium
          ..clear()
          ..addAll([
            for (var i = 0; i < _order.length; i++)
              if (statuts[i].isPremium && statuts[i].dailyQuotaExhausted)
                _order[i],
          ]);
      });
    } catch (_) {
      // Hors ligne : on affiche tout, le serveur tranchera à l'ouverture.
    }
  }

  bool get _premium =>
      (_premiumServeur ?? false) ||
      (ConsultationScope.maybeOf(context)?.quota?.isPremium ?? false);

  Future<void> _ouvrir(Widget ecran, String type) async {
    FirstPartyAnalyticsScope.maybeReadOf(context)
        ?.log('explorer_experience_opened', properties: {'source_type': type});
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ecran));
    if (!mounted) return;
    unawaited(ConsultationScope.maybeOf(context)?.refresh());
    unawaited(_charger());
  }

  /// Tirage écrit par le guide (02/12/2026) : le serveur est interrogé
  /// d'abord. Premium ou tirage disponible -> ouvert, sans fenêtre d'achat ;
  /// sinon fenêtre d'achat, puis ouverture si l'achat est validé.
  Future<void> _ouvrirTirageGuide(ExplorerExperience e) async {
    final type = e.sourceType;
    final ok = await verifierAccesExperience(context, experienceType: type);
    if (!ok || !mounted) {
      if (mounted) unawaited(_charger());
      return;
    }
    await _ouvrir(ecranExperience(type), type);
  }

  String _badge() {
    if (_premium) return 'Inclus';
    if (tiragesDisponibles(context) > 0) return '1 tirage';
    return libelleTirageAUnite(context);
  }

  @override
  Widget build(BuildContext context) {
    final guide =
        kExplorerExperiences
            .where((e) => e.isAvailable && tirageVisible(e.sourceType))
            .toList()
          ..sort(
            (a, b) => _order
                .indexOf(a.sourceType)
                .compareTo(_order.indexOf(b.sourceType)),
          )
          ..removeWhere(
            (e) => _premium && _faitsPremium.contains(e.sourceType),
          );
    // 22/11/2026 : 1 question Oui / Non par jour, gratuit comme Premium.
    final ouiNonRestants = kYesNoParJour - _ouiNonFaits;
    final offerts = <_Tuile>[
      if (!_carteFaite)
        _Tuile(
          cle: 'tirages-carte-du-jour',
          titre: 'Carte du jour',
          sousTitre: 'Une par jour',
          image: 'assets/images/tarot/l_etoile.png',
          onTap: () => _ouvrir(const CarteDuJourScreen(), 'carte_du_jour'),
        ),
      if (ouiNonRestants > 0 && tirageVisible('oui_non'))
        _Tuile(
          cle: 'tirages-oui-non',
          titre: 'Oui / Non',
          sousTitre: ouiNonRestants == 1
              ? '1 question aujourd’hui'
              : '$ouiNonRestants questions aujourd’hui',
          image: 'assets/images/tarot_card_back.webp',
          onTap: () => _ouvrir(const YesNoScreen(), 'oui_non'),
        ),
      if (!_chiffreFait)
        _Tuile(
          cle: 'tirages-chiffre',
          titre: 'Chiffre mystère',
          sousTitre: 'Je devine ton chiffre',
          image: 'assets/images/tarot/la_roue_de_fortune.png',
          onTap: () => _ouvrir(const ChiffreMystereScreen(), 'chiffre_mystere'),
        ),
      if (!_compatFaite && tirageVisible('compat_signes'))
        _Tuile(
          cle: 'tirages-compat-signes',
          titre: 'Signes du couple',
          sousTitre: 'Ton signe et le sien',
          // 02/12/2026 : une image propre à chaque expérience (la fumée
          // reste à « Compatibilité »).
          image: 'assets/images/tarot/le_monde.png',
          onTap: () => _ouvrir(const CompatSignesScreen(), 'compat_signes'),
        ),
    ];
    final credits = tiragesDisponibles(context);
    final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
    // Avis de recherche : masqué si coupé côté serveur, inconnu (hors ligne)
    // ou déjà fait aujourd'hui avec Premium.
    final avis = _avis;
    final avisVisible =
        avis != null && avis.actif && !(avis.premium && avis.faitAujourdhui);
    final avisTuile = !avisVisible
        ? null
        : _Tuile(
            cle: 'tirages-avis',
            titre: 'Avis de recherche',
            sousTitre: pourIphone(
              'Le visage de ta prochaine rencontre',
              'Le portrait de ton idéal',
            ),
            image: 'assets/images/tarot/l_amoureux.png',
            badge: detresse
                ? null
                : avis.gratuit
                ? 'Gratuit ce jour'
                : _badge(),
            onTap: _ouvrirAvis,
          );
    if (avisTuile != null && avis!.gratuit) offerts.add(avisTuile);
    final payants = <_Tuile>[
      if (avisTuile != null && !avis!.gratuit) avisTuile,
      for (final e in guide)
        _Tuile(
          cle: e.sourceType == 'tarot'
              ? 'explorer-tarot'
              : 'explorer-${e.sourceType}',
          titre: e.title,
          sousTitre: e.subtitle,
          image: 'assets/images/explorer/${e.sourceType}.jpg',
          badge: detresse ? null : _badge(),
          onTap: () => _ouvrirTirageGuide(e),
        ),
    ];
    return Container(
      key: const Key('explorer-screen'),
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: _charger,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Expériences',
                      style: AuryelText.displaySerif(fontSize: 34),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Choisis ton expérience du jour.',
                      style: AuryelText.quote(fontSize: 16),
                    ),
                    if (offerts.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const _Titre('GRATUITS AUJOURD’HUI'),
                      const SizedBox(height: 10),
                      _Grille(tuiles: offerts),
                    ],
                    if (payants.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _Titre(
                        _premium
                            ? 'INCLUS AVEC PREMIUM, UNE FOIS PAR JOUR'
                            : pourIphone(
                                'TIRAGES À L’UNITÉ',
                                'EXPÉRIENCES À L’UNITÉ',
                              ),
                      ),
                      if (!_premium && credits > 0 && !detresse) ...[
                        const SizedBox(height: 4),
                        Text(
                          credits == 1
                              ? pourIphone(
                                  'Tu as 1 tirage disponible.',
                                  'Tu as 1 expérience disponible.',
                                )
                              : pourIphone(
                                  'Tu as $credits tirages disponibles.',
                                  'Tu as $credits expériences disponibles.',
                                ),
                          key: const Key('tirages-credits'),
                          style: AuryelText.body(
                            fontSize: 13,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      _Grille(tuiles: payants),
                    ],
                    if (offerts.isEmpty && payants.isEmpty) ...[
                      const SizedBox(height: 40),
                      Text(
                        pourIphone(
                          'Tous tes tirages du jour sont faits. Reviens '
                              'demain : ils t’attendront.',
                          'Toutes tes expériences du jour sont faites. '
                              'Reviens demain : elles t’attendront.',
                        ),
                        key: const Key('tirages-tous-faits'),
                        textAlign: TextAlign.center,
                        style: AuryelText.body(
                          color: AuryelColors.textSecondary,
                        ),
                      ),
                    ],
                    // Lectures approfondies à l'unité (masquées en détresse).
                    const SizedBox(height: 18),
                    const ReadingsEntryCard(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Titre extends StatelessWidget {
  const _Titre(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Text(
    texte,
    style: AuryelText.overline(color: AuryelColors.goldLight)
        .copyWith(fontSize: 10.5, letterSpacing: 2.4),
  );
}

class _Grille extends StatelessWidget {
  const _Grille({required this.tuiles});

  final List<_Tuile> tuiles;

  /// 02/12/2026 (capture iPhone) : plus de trou en bas de la grille. Les
  /// lignes ont 3 vignettes ; s'il en reste 1 ou 2, elles s'élargissent pour
  /// remplir la ligne (même hauteur que les autres).
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const espace = 10.0;
      final largeur3 = (c.maxWidth - 2 * espace) / 3;
      final hauteur = largeur3 / 0.72;
      final n = tuiles.length;
      // 4 vignettes : 2 + 2 plutôt que 3 + 1.
      final lignes = <List<_Tuile>>[];
      var i = 0;
      while (i < n) {
        final reste = n - i;
        final taille = reste == 4 ? 2 : (reste >= 3 ? 3 : reste);
        lignes.add(tuiles.sublist(i, i + taille));
        i += taille;
      }
      return Column(
        children: [
          for (var l = 0; l < lignes.length; l++) ...[
            if (l > 0) const SizedBox(height: espace),
            SizedBox(
              height: hauteur,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < lignes[l].length; j++) ...[
                    if (j > 0) const SizedBox(width: espace),
                    Expanded(child: lignes[l][j]),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _Tuile extends StatelessWidget {
  const _Tuile({
    required this.cle,
    required this.titre,
    required this.sousTitre,
    required this.image,
    required this.onTap,
    this.badge,
  });

  final String cle;
  final String titre;
  final String sousTitre;
  final String image;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return Semantics(
      key: Key(cle),
      button: true,
      label: badge == null ? '$titre. $sousTitre' : '$titre. $badge',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AuryelColors.surface),
            Image.asset(
              image,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  // 02/12/2026 : dégradé plus sombre, le titre reste lisible
                  // sur les images claires (fumée, cristal).
                  stops: [0.1, 0.5, 1],
                  colors: [
                    Colors.transparent,
                    Color(0xB0120E17),
                    Color(0xFA120E17),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Un mot seul (« Compatibilité ») ne doit jamais être coupé
                  // en deux lignes : il rétrécit pour tenir sur une ligne.
                  if (titre.contains(' '))
                    Text(
                      titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AuryelText.displaySerif(
                        fontSize: 15.5,
                        height: 1.05,
                      ),
                    )
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        titre,
                        maxLines: 1,
                        softWrap: false,
                        style: AuryelText.displaySerif(
                          fontSize: 15.5,
                          height: 1.05,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    sousTitre,
                    // 02/12/2026 : sous-titre entier.
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AuryelText.body(
                      fontSize: 10.5,
                      height: 1.25,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null)
              // Le badge tient toujours dans la vignette (« Gratuit ce jour »
              // rétrécit au lieu d'être coupé sur un petit écran).
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      key: Key('$cle-badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AuryelColors.backgroundDeep.withValues(
                          alpha: 0.78,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AuryelColors.gold.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Text(
                        badge!,
                        maxLines: 1,
                        style: AuryelText.body(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: AuryelColors.glassBorder),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(onTap: onTap, borderRadius: radius),
            ),
          ],
        ),
      ),
    );
  }
}
