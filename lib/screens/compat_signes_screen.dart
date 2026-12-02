import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';

import '../data/signes_zodiaque.dart';
import '../data/tirages_du_jour.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_share.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import 'consultation_screen.dart';
import '../config/app_mode.dart';

/// Compatibilité par signes (18/11/2026, Nathanyel) : gratuite, sans IA.
/// Ton signe (repris de ton horoscope s'il est connu), son signe, puis la
/// lecture : en amour, au quotidien, ce qui vous rapproche / éloigne, conseil.
class CompatSignesScreen extends StatefulWidget {
  const CompatSignesScreen({
    super.key,
    this.monSigne,
    this.charger,
    this.lectureInitiale,
  });

  /// Lecture faite sur la page web (18/11/2026) : affichée tout de suite.
  final Map<String, dynamic>? lectureInitiale;

  /// Signe de la personne (slug), s'il est connu.
  final String? monSigne;

  /// Injecté par les tests : (a, b) -> lecture.
  final Future<Map<String, dynamic>> Function(String a, String b)? charger;

  @override
  State<CompatSignesScreen> createState() => _CompatSignesScreenState();
}

class _CompatSignesScreenState extends State<CompatSignesScreen> {
  String? _moi;
  String? _lui;
  Map<String, dynamic>? _lecture;
  bool _chargement = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _moi = widget.monSigne;
    _lecture = widget.lectureInitiale;
    if (_moi == null && widget.charger == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _signeConnu());
    }
  }

  /// Ton signe, repris de ton horoscope du jour s'il est connu.
  Future<void> _signeConnu() async {
    try {
      final auth = AuthScope.maybeOf(context);
      final api = auth?.rewardsApi;
      final token = await auth?.currentToken();
      if (api == null || token == null || token.isEmpty) return;
      final sky = await api.getSkyToday(token);
      final slug = slugDuSigne(sky.sign);
      if (mounted && slug != null && _moi == null) setState(() => _moi = slug);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _demander(String a, String b) async {
    final injecte = widget.charger;
    if (injecte != null) return injecte(a, b);
    final auth = AuthScope.of(context);
    final api = auth.rewardsApi;
    final token = await auth.currentToken();
    if (api == null || token == null || token.isEmpty) {
      throw StateError('hors_connexion');
    }
    return api.getCompatibiliteSignes(token, a: a, b: b);
  }

  Future<void> _lire() async {
    final a = _moi, b = _lui;
    if (a == null || b == null) return;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final l = await _demander(a, b);
      if (!mounted) return;
      setState(() => _lecture = l);
      unawaited(TiragesDuJour.marquer(TiragesDuJour.compatSignes));
    } catch (e) {
      // Réseau, session absente et réponse serveur ne se règlent pas de la
      // même façon : chacun a son message.
      if (mounted) {
        setState(
          () => _erreur = e is ApiNetworkException
              ? 'Connexion impossible. Vérifie ton réseau puis réessaie.'
              : e is StateError || e is ApiUnauthorizedException
              ? 'Reconnecte-toi pour lire la compatibilité de vos signes.'
              : 'La lecture n’a pas pu être préparée. Réessaie dans un '
                    'instant.',
        );
      }
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Widget _choix(String titre, String? valeur, ValueChanged<String> choisir) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titre,
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10.5, letterSpacing: 2.2),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in kSignesZodiaque)
                ChoiceChip(
                  key: Key('compat-$titre-${s.slug}'),
                  label: Text(s.nom),
                  selected: valeur == s.slug,
                  onSelected: (_) => choisir(s.slug),
                  selectedColor: AuryelColors.gold.withValues(alpha: 0.3),
                  backgroundColor: AuryelColors.glassSurface,
                  side: const BorderSide(color: AuryelColors.hairlineGold),
                  labelStyle: AuryelText.body(
                    fontSize: 13.5,
                    color: AuryelColors.textCream,
                  ),
                ),
            ],
          ),
        ],
      );

  void _parler(Map<String, dynamic> l) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConsultationScreen(
          showBack: true,
          pendingContext:
              'J’ai regardé notre compatibilité : ${l['titre']}. '
              '${l['resume']} Tu en penses quoi ?',
        ),
      ),
    );
  }

  Widget _resultat(Map<String, dynamic> l) {
    final sections = (l['sections'] as List?) ?? const [];
    List<String> liste(String k) =>
        ((l[k] as List?) ?? const []).map((e) => e.toString()).toList();
    final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
    return Column(
      key: const Key('compat-resultat'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${l['titre']}', style: AuryelText.displaySerif(fontSize: 30)),
        const SizedBox(height: 6),
        Text(
          '${l['resume']}',
          style: AuryelText.body(
            fontSize: 15,
            height: 1.5,
            color: AuryelColors.textCream,
          ),
        ),
        for (final s in sections) ...[
          const SizedBox(height: 14),
          _Bloc(
            titre: '${(s as Map)['titre']}'.toUpperCase(),
            texte: '${s['texte']}',
          ),
        ],
        const SizedBox(height: 14),
        _Bloc(
          titre: 'CE QUI VOUS RAPPROCHE',
          texte: liste('rapproche').map((e) => '·  $e').join('\n'),
        ),
        const SizedBox(height: 14),
        _Bloc(
          titre: 'CE QUI PEUT VOUS ÉLOIGNER',
          texte: liste('eloigne').map((e) => '·  $e').join('\n'),
        ),
        const SizedBox(height: 18),
        if (!detresse) ...[
          BoutonPartagerResultat(
            content: ExplorerShareContent(
              experienceType: 'compat_signes',
              label: 'COMPATIBILITÉ · ${'${l['titre']}'.toUpperCase()}',
              phrase: ExplorerShareContent.shorten('${l['resume']}'),
              invitation: 'Et toi, quelle est ta compatibilité ?',
            ),
          ),
          const SizedBox(height: 10),
        ],
        AuryelGoldButton(
          key: const Key('compat-talk'),
          label: coachText('En parler à mon guide'),
          onTap: () => _parler(l),
        ),
        const SizedBox(height: 10),
        Text(
          '${l['mention'] ?? ''}',
          textAlign: TextAlign.center,
          style: AuryelText.body(fontSize: 11.5, color: AuryelColors.textMuted),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = _lecture;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Text(
                  'AURYEL · SIGNES DU COUPLE',
                  style: AuryelText.overline(color: AuryelColors.goldLight)
                      .copyWith(fontSize: 10, letterSpacing: 2.6),
                ),
                const SizedBox(height: 14),
                if (l != null)
                  _resultat(l)
                else ...[
                  _choix('TON SIGNE', _moi, (v) => setState(() => _moi = v)),
                  const SizedBox(height: 20),
                  _choix('SON SIGNE', _lui, (v) => setState(() => _lui = v)),
                  const SizedBox(height: 24),
                  AuryelGoldButton(
                    key: const Key('compat-lire'),
                    label: _chargement
                        ? 'Lecture…'
                        : 'Voir notre compatibilité',
                    enabled: _moi != null && _lui != null && !_chargement,
                    onTap: _lire,
                  ),
                  if (_erreur != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _erreur!,
                      textAlign: TextAlign.center,
                      style: AuryelText.body(color: AuryelColors.textMuted),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bloc extends StatelessWidget {
  const _Bloc({required this.titre, required this.texte});

  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titre,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.2),
        ),
        const SizedBox(height: 6),
        Text(
          texte,
          style: AuryelText.body(
            fontSize: 14.5,
            height: 1.5,
            color: AuryelColors.textCream,
          ),
        ),
      ],
    ),
  );
}
