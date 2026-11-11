// Message vocal du guide dans le fil (11/11/2026, décision de Nathanyel) :
// la présentation vocale ne se lance plus toute seule au début de la
// conversation. Elle arrive comme un message vocal (bouton lecture + durée),
// écouté seulement si la personne appuie dessus. Rien n'attend son écoute.

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/advisor_audio.dart';
import '../theme/auryel_theme.dart';

/// Durée (secondes) des présentations vocales livrées avec l'appli.
const Map<String, int> kDureesVocaux = {
  'vocaux/cassandre_presentation.mp3': 16,
  'vocaux/ezra_presentation.mp3': 21,
  'vocaux/kael_presentation.mp3': 13,
  'vocaux/luna_presentation.mp3': 16,
  'vocaux/maia_presentation.mp3': 15,
  'vocaux/myriam_presentation.mp3': 16,
  'vocaux/orion_presentation.mp3': 17,
  'vocaux/raphael_presentation.mp3': 17,
  'vocaux/selena_presentation.mp3': 19,
  'vocaux/thea_presentation.mp3': 15,
};

String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class MessageVocal extends StatefulWidget {
  const MessageVocal({
    super.key,
    required this.assetPath,
    this.audio,
    this.onEcoute,
  });

  /// Chemin relatif à `assets/` (convention `AssetSource`).
  final String assetPath;

  /// Lecteur injectable (tests). Par défaut : audioplayers.
  final AdvisorAudio? audio;

  /// Appelé à chaque lecture lancée (mesure).
  final VoidCallback? onEcoute;

  @override
  State<MessageVocal> createState() => _MessageVocalState();
}

class _MessageVocalState extends State<MessageVocal> {
  AdvisorAudio? _audio;
  Timer? _minuteur;
  int _ecoule = 0;
  bool _enLecture = false;

  int get _duree => kDureesVocaux[widget.assetPath] ?? 0;

  @override
  void dispose() {
    _minuteur?.cancel();
    final a = _audio;
    if (a != null) {
      unawaited(a.stop());
      a.dispose();
    }
    super.dispose();
  }

  Future<void> _basculer() async {
    if (_enLecture) {
      _minuteur?.cancel();
      await _audio?.stop();
      if (mounted) setState(() => _enLecture = false);
      return;
    }
    _audio ??= widget.audio ?? AudioPlayersAdvisorAudio();
    widget.onEcoute?.call();
    setState(() {
      _enLecture = true;
      _ecoule = 0;
    });
    unawaited(_audio!.play(widget.assetPath));
    _minuteur?.cancel();
    _minuteur = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _ecoule++);
      if (_duree > 0 && _ecoule >= _duree) {
        t.cancel();
        setState(() {
          _enLecture = false;
          _ecoule = 0;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final progression = _duree > 0 ? (_ecoule / _duree).clamp(0.0, 1.0) : 0.0;
    return Semantics(
      button: true,
      label: _enLecture
          ? 'Arrêter le message vocal'
          : 'Écouter le message vocal',
      child: GestureDetector(
        key: const Key('message-vocal'),
        onTap: _basculer,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
          width: 230,
          decoration: BoxDecoration(
            color: Color.alphaBlend(
              AuryelColors.glassSurface,
              AuryelColors.backgroundMid,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(color: AuryelColors.hairlineGold),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AuryelColors.gold,
                ),
                child: Icon(
                  _enLecture ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: AuryelColors.backgroundDeep,
                  size: 24,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: _Onde(progression: progression)),
              const SizedBox(width: 10),
              Text(
                _mmss(_enLecture ? _duree - _ecoule : _duree),
                key: const Key('message-vocal-duree'),
                style: AuryelText.body(
                  fontSize: 12.5,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Petite onde fixe ; la partie écoutée passe en doré.
class _Onde extends StatelessWidget {
  const _Onde({required this.progression});
  final double progression;

  static const _hauteurs = <double>[
    6.0,
    12,
    18,
    10,
    22,
    14,
    8,
    16,
    24,
    12,
    7,
    15,
    20,
    11,
    6,
    13,
    19,
    9,
    14,
    7,
  ];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (var i = 0; i < _hauteurs.length; i++)
        Container(
          width: 3,
          height: _hauteurs[i],
          decoration: BoxDecoration(
            color: i / _hauteurs.length < progression
                ? AuryelColors.gold
                : AuryelColors.textMuted.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}
