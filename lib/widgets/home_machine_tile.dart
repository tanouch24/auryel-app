import 'dart:async';

import 'package:flutter/material.dart';

import '../api/rewards_api.dart';
import '../screens/salle_coffre_screen.dart';
import '../screens/salle_gratter_screen.dart';
import '../screens/salle_pendule_screen.dart';
import '../screens/salle_roue_screen.dart';
import '../screens/salle_tarot_screen.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';
import 'home_daily_tiles.dart';
import 'icones_gravees.dart';
import 'main_nav_scope.dart';
import 'salle_commun.dart';
import 'tuiles_animees.dart';

/// Vignette « La Salle du Tarot » (les cinq jeux gratuits du jour ; le nom
/// de fichier et de classe vient de la Machine des Arcanes, son premier jeu).
///
/// Elle n'existe que si le serveur répond `disponible: true` : pendant le
/// chargement, en cas d'erreur, sans session ou pour un compte exclu, elle
/// ne prend aucune place (le serveur est la seule source : ni détresse ni âge
/// ne sont recalculés ici). Un appui ouvre la Salle ; au retour et à chaque
/// retour de l'appli au premier plan, l'état est relu. Une relecture qui
/// échoue garde le dernier état connu.
/// Fourni par la rangée d'accueil : la tuile y publie si elle est visible.
class HomeMachineVisibilite extends InheritedWidget {
  const HomeMachineVisibilite({
    super.key,
    required this.visible,
    required super.child,
  });

  final ValueNotifier<bool> visible;

  static HomeMachineVisibilite? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeMachineVisibilite>();

  @override
  bool updateShouldNotify(HomeMachineVisibilite old) => old.visible != visible;
}

class HomeMachineTile extends StatefulWidget {
  const HomeMachineTile({super.key, this.chargerEtat, this.grande = false});

  /// 21/12/2026 : grande carte d'accueil (image du salon, jetons, bouton
  /// « Entrer ») au lieu de la petite tuile de la rangée.
  final bool grande;

  /// Injecté par les tests ; sinon `salleEtat` avec le jeton courant.
  final Future<SalleEtat> Function()? chargerEtat;

  /// « 1 jeton », « 3 jetons ».
  static String jetonsLibelle(int n) => '$n jeton${n > 1 ? 's' : ''}';

  @override
  State<HomeMachineTile> createState() => _HomeMachineTileState();
}

class _HomeMachineTileState extends State<HomeMachineTile>
    with WidgetsBindingObserver {
  SalleEtat? _etat;
  bool _lance = false;
  int? _ongletVu;
  ValueNotifier<bool>? _visibilite;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visibilite = HomeMachineVisibilite.maybeOf(context)?.visible;
    // Les onglets restent montés : on relit quand l'Accueil redevient visible.
    final onglet = MainNavScope.maybeOf(context)?.currentIndex;
    final revient =
        onglet == kTabHome && _ongletVu != null && _ongletVu != kTabHome;
    _ongletVu = onglet;
    if (!_lance) {
      _lance = true;
      unawaited(_relire());
    } else if (revient) {
      unawaited(_relire());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_relire());
  }

  /// Source de l'état : l'injection des tests, ou le serveur avec le jeton.
  /// `null` : pas de session, donc rien à charger.
  Future<SalleEtat>? _source() {
    final injecte = widget.chargerEtat;
    if (injecte != null) return injecte();
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return null;
    return () async {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) throw StateError('session');
      return api.salleEtat(token);
    }();
  }

  Future<void> _relire() async {
    try {
      final f = _source();
      if (f == null) return;
      final e = await f;
      if (!mounted) return;
      setState(() => _etat = e);
      _visibilite?.value = e.disponible;
    } catch (_) {
      // Dernier état connu conservé, aucune erreur affichée.
    }
  }

  Future<String> _bearer() async {
    final token = await AuthScope.maybeOf(context)?.currentToken();
    if (token == null || token.isEmpty) throw StateError('session');
    return token;
  }

  Future<void> _ouvrir() async {
    final injecte = widget.chargerEtat;
    final api = AuthScope.maybeOf(context)?.rewardsApi;
    if (injecte == null && api == null) return;
    // L'écran est poussé hors de l'onglet : on garde ici le moyen d'y revenir.
    final nav = MainNavScope.maybeOf(context);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SalleTarotScreen(
          onSuite: nav == null
              ? null
              : (choix) => nav.goToTab(
                  choix == 'tirage' ? kTabExplorer : kTabConsultation,
                ),
          chargerEtat: injecte ?? () async => api!.salleEtat(await _bearer()),
          onJouer: (jeu, choix) async =>
              api!.salleJouer(await _bearer(), jeu: jeu, choix: choix),
          chargerMachine: () async => api!.machineEtat(await _bearer()),
          onTirerMachine: () async => api!.machineTirer(await _bearer()),
          onEchanger: (choix, ref) async =>
              api!.machineEchanger(await _bearer(), choix: choix, ref: ref),
          ecransJeux: {
            'roue': (ctx) {
              final c = SalleContexte.maybeOf(ctx)!;
              return SalleRoueScreen(onJouer: c.onJouer, partieDuJour: c.jeu);
            },
            'gratter': (ctx) {
              final c = SalleContexte.maybeOf(ctx)!;
              return SalleGratterScreen(
                onJouer: c.onJouer,
                partieDuJour: c.jeu,
              );
            },
            'coffre': (ctx) {
              final c = SalleContexte.maybeOf(ctx)!;
              return SalleCoffreScreen(onJouer: c.onJouer, partieDuJour: c.jeu);
            },
            'pendule': (ctx) {
              final c = SalleContexte.maybeOf(ctx)!;
              return SallePenduleScreen(
                onJouer: c.onJouer,
                partieDuJour: c.jeu,
              );
            },
          },
        ),
      ),
    );
    if (mounted) unawaited(_relire());
  }

  @override
  Widget build(BuildContext context) {
    final etat = _etat;
    // Absente : aucun emplacement dans la rangée (voir HomeDailyTilesRow).
    if (etat == null || !etat.disponible) return const SizedBox.shrink();
    final fait = etat.toutJoue;
    final sousTitre = fait
        ? 'Reviens demain — ${HomeMachineTile.jetonsLibelle(etat.jetons)}'
        : 'Tes jeux du jour t’attendent';
    // Tient sur deux lignes sans mot coupé (« La Salle du / Tarot »).
    const titre = 'La Salle du Tarot';
    if (widget.grande) return _grande(etat, fait, sousTitre, titre);
    return Stack(
      key: const Key('accueil-machine'),
      children: [
        HomeDailyTile(
          icone: IconeAuryel.etoile,
          fond: const CarteFlottante(image: 'assets/images/tarot/la_lune.png'),
          title: titre,
          snippet: sousTitre,
          pastille: fait ? 'À demain' : null,
          semanticsLabel: '$titre. $sousTitre',
          onTap: _ouvrir,
        ),
        if (!fait)
          Positioned(
            top: 6,
            right: 6,
            child: IgnorePointer(
              child: Container(
                key: const Key('accueil-machine-point'),
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuryelColors.gold,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _grande(SalleEtat etat, bool fait, String sousTitre, String titre) {
    return Semantics(
      button: true,
      label: '$titre. $sousTitre',
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('accueil-machine'),
        onTap: _ouvrir,
        child: Container(
          height: 210,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AuryelColors.gold.withValues(alpha: 0.55),
            ),
            boxShadow: [
              BoxShadow(
                color: AuryelColors.gold.withValues(alpha: 0.18),
                blurRadius: 24,
                spreadRadius: 1,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/images/salle/salon-m.webp',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.35),
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Color(0xFF1B1030)),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xE6120A1E)],
                    stops: [0.25, 1],
                  ),
                ),
              ),
              Positioned(
                top: 14,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xB3120A1E),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AuryelColors.gold.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    fait
                        ? 'À demain'
                        : '6 jeux gratuits · ${HomeMachineTile.jetonsLibelle(etat.jetons)}',
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.goldLight,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            titre,
                            style: AuryelText.displaySerif(
                              fontSize: 28,
                              weight: 600,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sousTitre,
                            style: AuryelText.body(
                              fontSize: 15,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE9CB7E), Color(0xFFB8934A)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        fait ? 'Revoir' : 'Entrer',
                        style: AuryelText.body(
                          fontSize: 15,
                          color: const Color(0xFF1B1030),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!fait)
                Positioned(
                  top: 20,
                  right: 18,
                  child: IgnorePointer(
                    child: Container(
                      key: const Key('accueil-machine-point'),
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AuryelColors.gold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
