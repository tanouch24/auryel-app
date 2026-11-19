// « Ton mot de motivation » (19/11/2026, demande de Nathanyel) : une phrase
// par jour en bas de l'Accueil, tirée des 50 phrases du Réveil
// (assets/wake_motivations/phrases.txt). Même phrase toute la journée.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/auryel_theme.dart';

/// Retire la numérotation « 001 — » des lignes du fichier.
String phraseSansNumero(String ligne) =>
    ligne.replaceFirst(RegExp(r'^\s*\d+\s*[—–-]\s*'), '').trim();

/// Phrase du jour : la même du matin au soir, une autre le lendemain.
String? phraseDuJour(List<String> phrases, DateTime jour) {
  if (phrases.isEmpty) return null;
  final debut = DateTime(jour.year);
  final rang = DateTime(
    jour.year,
    jour.month,
    jour.day,
  ).difference(debut).inDays;
  return phrases[(rang + jour.year) % phrases.length];
}

class MotivationDuJour extends StatefulWidget {
  const MotivationDuJour({super.key, this.chargeur, this.maintenant});

  /// Tests : les phrases.
  final Future<List<String>> Function()? chargeur;

  /// Tests : la date.
  final DateTime Function()? maintenant;

  @override
  State<MotivationDuJour> createState() => _MotivationDuJourState();
}

class _MotivationDuJourState extends State<MotivationDuJour> {
  String? _phrase;

  @override
  void initState() {
    super.initState();
    unawaited(_charger());
  }

  Future<List<String>> _phrases() async {
    final injecte = widget.chargeur;
    if (injecte != null) return injecte();
    final brut = await rootBundle.loadString(
      'assets/wake_motivations/phrases.txt',
    );
    return brut
        .split(RegExp(r'\r?\n'))
        .map(phraseSansNumero)
        .where((l) => l.isNotEmpty)
        .toList();
  }

  Future<void> _charger() async {
    try {
      final phrases = await _phrases();
      final jour = (widget.maintenant ?? DateTime.now)();
      if (mounted) setState(() => _phrase = phraseDuJour(phrases, jour));
    } catch (_) {
      // Fichier absent : on n'affiche rien.
    }
  }

  @override
  Widget build(BuildContext context) {
    final phrase = _phrase;
    if (phrase == null) return const SizedBox.shrink();
    return Container(
      key: const Key('home-motivation'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TON MOT DE MOTIVATION',
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(fontSize: 10.5, letterSpacing: 2.4),
          ),
          const SizedBox(height: 8),
          Text(
            phrase,
            key: const Key('home-motivation-texte'),
            style: AuryelText.displaySerif(fontSize: 20),
          ),
        ],
      ),
    );
  }
}
