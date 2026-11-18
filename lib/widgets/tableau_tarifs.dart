// Tableau des formules de l'onglet Tarifs (18/11/2026, Nathanyel) : ce que
// donne chaque formule, en un coup d'œil. Deux colonnes (la formule et son
// prix, puis ce qu'elle donne) pour rester lisible sur un téléphone de
// 360 dp. Les prix viennent du Store (repli sur les prix de référence).
// Jamais affiché en détresse (aucune comparaison commerciale).

import 'package:flutter/material.dart';

import '../data/purchase.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';

class TableauTarifs extends StatelessWidget {
  const TableauTarifs({super.key, required this.controller});

  final PurchaseController controller;

  String _prix(String id, String repli) {
    final p = controller.packProduct(id)?.price.trim();
    return (p == null || p.isEmpty) ? repli : p;
  }

  @override
  Widget build(BuildContext context) {
    final premium = controller.offreMensuelle?.prixMensuel ?? '6,99 €';
    final formules = <(String, String, List<String>, bool)>[
      (
        'Gratuit',
        '0 €',
        const [
          'Carte du jour et horoscope',
          '3 questions Oui / Non par jour',
          '3 réponses offertes de ton guide',
          'Tirages écrits par ton guide : 0,99 € l’unité',
        ],
        false,
      ),
      (
        '1 consultation',
        _prix(kConsultationProductId, '1,99 €'),
        const [
          '20 réponses de ton guide',
          '1 tirage offert',
          'Sans date limite',
        ],
        false,
      ),
      (
        '3 consultations',
        _prix(kPack3ConsultationsProductId, '4,99 €'),
        const [
          '60 réponses de ton guide',
          '3 tirages offerts',
          'Sans date limite',
        ],
        false,
      ),
      (
        'Premium',
        '$premium par mois',
        const [
          '100 réponses de ton guide par mois',
          'Chaque tirage du guide, une fois par jour',
          'Questions Oui / Non sans limite',
          'Résiliable à tout moment',
        ],
        true,
      ),
    ];
    return Container(
      key: const Key('tableau-tarifs'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Ce que tu as avec chaque formule',
            style: AuryelText.body(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 6),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.3),
              1: FlexColumnWidth(2),
            },
            border: const TableBorder(
              horizontalInside: BorderSide(color: AuryelColors.glassBorder),
            ),
            children: [
              for (final (nom, prix, lignes, mis) in formules)
                TableRow(
                  key: ValueKey('tableau-$nom'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nom,
                            style: AuryelText.body(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: mis
                                  ? AuryelColors.goldLight
                                  : AuryelColors.textCream,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            prix,
                            style: AuryelText.body(
                              fontSize: 12.5,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final l in lignes)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                l,
                                style: AuryelText.body(
                                  fontSize: 12.5,
                                  height: 1.3,
                                  color: AuryelColors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
