import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_mode.dart';
import '../data/tarot_deck.dart';
import '../data/tirages_du_jour.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/salle_commun.dart';
import '../widgets/tarot_card_back.dart';
import 'onboarding/jeux/jeux_widgets.dart';

import '../data/heure_paris.dart';

/// Carte du jour (22/11/2026) : UNE carte, une fois par jour, gratuite et
/// sans IA. Avant, la tuile ouvrait un tirage de 3 cartes gratuit et sans
/// limite (le même que le tarot payant). La carte du jour est gardée sur le
/// téléphone : la rouvrir le même jour montre la même carte.
class CarteDuJourScreen extends StatefulWidget {
  const CarteDuJourScreen({super.key, this.random, this.now, this.onParler});

  /// Donné par le salon : la sortie devient « Retour au salon » / guide.
  final void Function(String aDire)? onParler;

  /// Tests : tirage et date figés.
  final Random? random;
  final DateTime Function()? now;

  static const String cle = 'carte_du_jour_v2';

  @override
  State<CarteDuJourScreen> createState() => _CarteDuJourScreenState();
}

class _CarteDuJourScreenState extends State<CarteDuJourScreen> {
  TarotArcana? _carte;
  bool _revelee = false;
  bool _pret = false;

  DateTime get _maintenant => widget.now?.call() ?? DateTime.now();

  String get _jour => jourParis(_maintenant);

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    String? garde;
    try {
      final p = await SharedPreferences.getInstance();
      garde = p.getString(CarteDuJourScreen.cle);
    } catch (_) {}
    TarotArcana? carte;
    if (garde != null && garde.startsWith('$_jour|')) {
      final cle = garde.substring(_jour.length + 1);
      for (final a in kTarotMajorArcana) {
        if (a.key == cle) carte = a;
      }
    }
    if (!mounted) return;
    setState(() {
      _carte = carte;
      _revelee = carte != null;
      _pret = true;
    });
  }

  Future<void> _reveler() async {
    if (_revelee) return;
    final rnd = widget.random ?? Random();
    final carte = kTarotMajorArcana[rnd.nextInt(kTarotMajorArcana.length)];
    setState(() {
      _carte = carte;
      _revelee = true;
    });
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(CarteDuJourScreen.cle, '$_jour|${carte.key}');
    } catch (_) {}
    await TiragesDuJour.marquer(TiragesDuJour.carteDuJour, now: _maintenant);
  }

  @override
  Widget build(BuildContext context) {
    final carte = _carte;
    return Scaffold(
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      key: const Key('carte-du-jour-retour'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const BackButtonIcon(),
                    ),
                  ),
                  Expanded(
                    child: !_pret
                        ? const SizedBox.shrink()
                        : !_revelee || carte == null
                        ? JeuEcran(
                            surTitre: 'TA CARTE DU JOUR',
                            titre: 'Une carte pour ta journée…',
                            centre: const SizedBox(
                              height: 210,
                              child: TarotCardBack(),
                            ),
                            bas: AuryelGoldButton(
                              key: const Key('carte-du-jour-reveler'),
                              label: 'Révéler ma carte',
                              onTap: _reveler,
                            ),
                          )
                        : JeuEcran(
                            surTitre: 'TA CARTE DU JOUR',
                            centre: CarteRetournee(
                              key: const Key('carte-du-jour-carte'),
                              carte: carte,
                            ),
                            texte: coachText(
                              '${carte.interpretation}\nTa prochaine carte '
                              't’attend demain.',
                            ),
                            bas: widget.onParler == null
                                ? AuryelGoldButton(
                                    key: const Key('carte-du-jour-fermer'),
                                    label: 'Fermer',
                                    onTap: () =>
                                        Navigator.of(context).maybePop(),
                                  )
                                : SalleSortie(
                                    onParler: widget.onParler!,
                                    aDire:
                                        'Ma carte du jour : ${carte.name}. '
                                        '« ${coachText(carte.interpretation)} »',
                                  ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
