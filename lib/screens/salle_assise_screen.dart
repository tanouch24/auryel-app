import 'package:flutter/material.dart';

import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/salle_commun.dart';

const Map<String, (String, String)> _places = {
  'carte': ('Tu es à la table de la carte', 'Une carte pour ta journée.'),
  'roue': (
    'Tu es à la table de la roue',
    'Le signe qui veille sur toi aujourd’hui.',
  ),
  'coffre': (
    'Tu es à la table du coffre',
    'Trois coffres, un seul choix, une carte pour toi.',
  ),
  'gratter': (
    'Tu es à la table des cartes à gratter',
    'Trois mots t’attendent sous l’or.',
  ),
  'pendule': (
    'Tu es à la table du pendule',
    'Choisis ce qui t’occupe, le pendule te guide.',
  ),
  'machine': (
    'Tu es à la table de la machine',
    'Trois arcanes s’alignent et t’apportent un message.',
  ),
};

/// Assis à une table du salon, avant de jouer.
class SalleAssiseScreen extends StatelessWidget {
  const SalleAssiseScreen({
    super.key,
    required this.table,
    required this.onJouer,
  });

  /// carte, roue, coffre, gratter, pendule ou machine.
  final String table;

  /// Reçoit le contexte de cet écran, à remplacer par le jeu.
  final void Function(BuildContext context) onJouer;

  @override
  Widget build(BuildContext context) {
    final (titre, phrase) = _places[table]!;
    return Scaffold(
      key: const Key('salle-assise'),
      backgroundColor: AuryelColors.backgroundDeep,
      body: SalleFond(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      'assets/images/salle/assis-$table.webp',
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.center,
                          end: Alignment.bottomCenter,
                          colors: [
                            AuryelColors.backgroundDeep.withValues(alpha: 0),
                            AuryelColors.backgroundDeep,
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      top: 8,
                      child: IconButton(
                        tooltip: 'Retour',
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: IconButton.styleFrom(
                          backgroundColor: AuryelColors.backgroundDeep
                              .withValues(alpha: 0.75),
                          side: const BorderSide(color: AuryelColors.gold),
                        ),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
                child: Column(
                  children: [
                    Text(
                      titre,
                      textAlign: TextAlign.center,
                      style: AuryelText.displaySerif(
                        fontSize: 27,
                        weight: 600,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      phrase,
                      textAlign: TextAlign.center,
                      style: AuryelText.bodySecondary(),
                    ),
                    const SizedBox(height: 18),
                    AuryelGoldButton(
                      key: const Key('salle-jouer'),
                      label: 'Jouer',
                      onTap: () => onJouer(context),
                    ),
                    const SizedBox(height: 10),
                    SalleBoutonFilet(
                      key: const Key('salle-assise-retour'),
                      label: 'Retour au salon',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
