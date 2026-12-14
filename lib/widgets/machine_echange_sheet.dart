import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';

/// Feuille d'échange des jetons de La Machine des Arcanes.
///
/// Une ligne par offre reçue du serveur. Un appui ouvre une confirmation ;
/// la clé `ref` (UUID v4) naît à l'ouverture de cette confirmation et sert à
/// tous les nouveaux essais de cette même confirmation. Rend le dernier
/// échange réussi (ou null).
Future<MachineEchangeResultat?> montrerMachineEchange(
  BuildContext context, {
  required int jetons,
  required List<MachineEchangeOffre> offres,
  required Future<MachineEchangeResultat> Function(String choix, String ref)
  onEchanger,
  List<Duration> retryDelays = const [
    Duration(seconds: 1),
    Duration(seconds: 3),
  ],
}) {
  return showModalBottomSheet<MachineEchangeResultat>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AuryelColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _FeuilleEchange(
      jetons: jetons,
      offres: offres,
      onEchanger: onEchanger,
      retryDelays: retryDelays,
    ),
  );
}

/// UUID v4 (RFC 4122) tiré de `Random.secure()`.
String _uuidV4() {
  final r = math.Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int from, int to) => b
      .sublist(from, to)
      .map((e) => e.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${h(0, 4)}-${h(4, 6)}-${h(6, 8)}-${h(8, 10)}-${h(10, 16)}';
}

class _FeuilleEchange extends StatefulWidget {
  const _FeuilleEchange({
    required this.jetons,
    required this.offres,
    required this.onEchanger,
    required this.retryDelays,
  });

  final int jetons;
  final List<MachineEchangeOffre> offres;
  final Future<MachineEchangeResultat> Function(String choix, String ref)
  onEchanger;
  final List<Duration> retryDelays;

  @override
  State<_FeuilleEchange> createState() => _FeuilleEchangeState();
}

class _FeuilleEchangeState extends State<_FeuilleEchange> {
  late int _jetons = widget.jetons;
  late List<MachineEchangeOffre> _offres = List.of(widget.offres);

  MachineEchangeOffre? _choisie; // non nul : confirmation ouverte
  String? _ref; // créée à l'ouverture de la confirmation
  bool _enCours = false;
  String? _message;
  MachineEchangeResultat? _fait; // dernier échange réussi

  static String _nom(String choix) =>
      choix == 'tirage' ? '1 tirage au choix' : '1 réponse';

  static String _libelle(MachineEchangeOffre o) => o.choix == 'tirage'
      ? '1 tirage au choix — ${o.cout} jetons'
      : '1 réponse de ton guide — ${o.cout} jetons';

  static String _jetonsTxt(int n) => '$n jeton${n > 1 ? 's' : ''}';

  void _ouvrirConfirmation(MachineEchangeOffre o) {
    setState(() {
      _choisie = o;
      _ref = _uuidV4();
      _message = null;
    });
  }

  void _retour() {
    if (_enCours) return;
    setState(() {
      _choisie = null;
      _ref = null;
      _message = null;
    });
  }

  Future<MachineEchangeResultat> _appelerAvecReprise(
    String choix,
    String ref,
  ) async {
    for (var essai = 0; ; essai++) {
      try {
        return await widget.onEchanger(choix, ref);
      } on ApiException {
        rethrow;
      } catch (_) {
        if (essai >= widget.retryDelays.length || !mounted) rethrow;
        await Future<void>.delayed(widget.retryDelays[essai]);
      }
    }
  }

  Future<void> _confirmer() async {
    final offre = _choisie;
    final ref = _ref;
    if (_enCours || offre == null || ref == null) return;
    setState(() {
      _enCours = true;
      _message = null;
    });
    try {
      final r = await _appelerAvecReprise(offre.choix, ref);
      if (!mounted) return;
      setState(() {
        _enCours = false;
        _fait = r;
        _jetons = r.jetons;
        _message = "C'est ajouté à ton compte.";
        _choisie = null;
        _ref = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _enCours = false;
        if (e.statusCode == 409 && e.code == 'insufficient_tokens') {
          final j = e.details?['jetons'];
          if (j is num) _jetons = j.toInt();
          _message = 'Il te manque des jetons.';
        } else if (e.code == 'premium_reply_only') {
          _offres = _offres.where((o) => o.choix == 'reponse').toList();
          _choisie = null;
          _ref = null;
        } else {
          _message = "Ce n'est pas disponible pour le moment.";
        }
      });
    } catch (_) {
      if (!mounted) return;
      // Coupure persistante : la confirmation reste ouverte, même `ref`.
      setState(() {
        _enCours = false;
        _message = "Ça n'a pas pu se faire. Réessaie.";
      });
    }
  }

  void _fermer() => Navigator.of(context).pop(_fait);

  @override
  Widget build(BuildContext context) {
    final bas = MediaQuery.of(context).viewPadding.bottom;
    return PopScope<MachineEchangeResultat>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _fermer();
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 24 + bas),
        child: SingleChildScrollView(
          key: const Key('echange-feuille'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AuryelColors.glassBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Échanger tes jetons',
                style: AuryelText.screenTitle(),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Tu as ${_jetonsTxt(_jetons)}',
                key: const Key('echange-solde'),
                style: AuryelText.body(color: AuryelColors.textMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              if (_choisie != null)
                ..._confirmation(_choisie!)
              else
                ..._liste(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _messageWidget() => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Semantics(
      liveRegion: true,
      child: Text(
        _message!,
        key: const Key('echange-message'),
        textAlign: TextAlign.center,
        style: AuryelText.body(color: AuryelColors.goldLight),
      ),
    ),
  );

  List<Widget> _liste() {
    return [
      if (_offres.isEmpty)
        Text(
          'Rien à échanger pour le moment.',
          textAlign: TextAlign.center,
          style: AuryelText.body(color: AuryelColors.textMuted),
        ),
      for (final o in _offres) ...[_ligne(o), const SizedBox(height: 10)],
      if (_message != null) _messageWidget(),
      const SizedBox(height: 14),
      if (_fait != null)
        AuryelGoldButton(
          key: const Key('echange-fermer'),
          label: 'Fermer',
          onTap: _fermer,
        )
      else
        TextButton(
          key: const Key('echange-fermer'),
          onPressed: _fermer,
          child: Text(
            'Fermer',
            style: AuryelText.body(color: AuryelColors.textMuted),
          ),
        ),
    ];
  }

  Widget _ligne(MachineEchangeOffre o) {
    final manque = o.cout - _jetons;
    final actif = manque <= 0;
    return Material(
      key: Key('echange-${o.choix}'),
      color: AuryelColors.glassSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: actif ? AuryelColors.hairlineGold : AuryelColors.glassBorder,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: actif ? () => _ouvrirConfirmation(o) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _libelle(o),
                  style: AuryelText.body(
                    fontWeight: FontWeight.w600,
                    color: actif
                        ? AuryelColors.textCream
                        : AuryelColors.textMuted,
                  ),
                ),
              ),
              if (!actif)
                Text(
                  'Encore ${_jetonsTxt(manque)}',
                  style: AuryelText.body(
                    fontSize: 13,
                    color: AuryelColors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _confirmation(MachineEchangeOffre o) {
    return [
      Text(
        'Échanger ${_jetonsTxt(o.cout)} contre ${_nom(o.choix)} ?',
        textAlign: TextAlign.center,
        style: AuryelText.cardTitle(color: AuryelColors.textCream),
      ),
      if (_message != null) _messageWidget(),
      const SizedBox(height: 18),
      AuryelGoldButton(
        key: const Key('echange-confirmer'),
        label: 'Échanger',
        enabled: !_enCours,
        onTap: _confirmer,
      ),
      const SizedBox(height: 6),
      TextButton(
        key: const Key('echange-retour'),
        onPressed: _enCours ? null : _retour,
        child: Text(
          'Retour',
          style: AuryelText.body(color: AuryelColors.textMuted),
        ),
      ),
    ];
  }
}
