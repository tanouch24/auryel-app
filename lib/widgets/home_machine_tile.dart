import 'dart:async';

import 'package:flutter/material.dart';

import '../api/rewards_api.dart';
import '../screens/machine_arcanes_screen.dart';
import '../state/auth_controller.dart';
import '../theme/auryel_theme.dart';
import 'home_daily_tiles.dart';
import 'icones_gravees.dart';

/// Vignette « La Machine des Arcanes » (rituel gratuit du jour).
///
/// Elle n'existe que si le serveur répond `disponible: true` : pendant le
/// chargement, en cas d'erreur, sans session ou pour un compte exclu, elle
/// ne prend aucune place (le serveur est la seule source : ni détresse ni âge
/// ne sont recalculés ici). Un appui ouvre l'écran ; au retour et à chaque
/// retour de l'appli au premier plan, l'état est relu. Une relecture qui
/// échoue garde le dernier état connu.
class HomeMachineTile extends StatefulWidget {
  const HomeMachineTile({super.key, this.chargerEtat});

  /// Injecté par les tests ; sinon `machineEtat` avec le jeton courant.
  final Future<MachineEtat> Function()? chargerEtat;

  /// « 1 jeton », « 3 jetons ».
  static String jetonsLibelle(int n) => '$n jeton${n > 1 ? 's' : ''}';

  @override
  State<HomeMachineTile> createState() => _HomeMachineTileState();
}

class _HomeMachineTileState extends State<HomeMachineTile>
    with WidgetsBindingObserver {
  MachineEtat? _etat;
  bool _lance = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_lance) {
      _lance = true;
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
  Future<MachineEtat>? _source() {
    final injecte = widget.chargerEtat;
    if (injecte != null) return injecte();
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null) return null;
    return () async {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) throw StateError('session');
      return api.machineEtat(token);
    }();
  }

  Future<void> _relire() async {
    try {
      final f = _source();
      if (f == null) return;
      final e = await f;
      if (mounted) setState(() => _etat = e);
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
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MachineArcanesScreen(
          chargerEtat: injecte ?? () async => api!.machineEtat(await _bearer()),
          onTirer: () async => api!.machineTirer(await _bearer()),
          onEchanger: (choix, ref) async =>
              api!.machineEchanger(await _bearer(), choix: choix, ref: ref),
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
    final fait = etat.tirageDuJour != null;
    final sousTitre = fait
        ? 'Reviens demain — ${HomeMachineTile.jetonsLibelle(etat.jetons)}'
        : 'Ton tirage du jour t’attend';
    const titre = 'La Machine des Arcanes';
    // Posée directement dans la rangée : elle apporte sa gouttière et son
    // emplacement seulement quand elle est visible.
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Stack(
          key: const Key('accueil-machine'),
          children: [
            HomeDailyTile(
              icone: IconeAuryel.etoile,
              title: titre,
              snippet: sousTitre,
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
        ),
      ),
    );
  }
}
