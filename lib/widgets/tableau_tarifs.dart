// Tableau des formules de l'onglet Tarifs (18/11/2026, Nathanyel) : ce que
// donne chaque formule, en un coup d'œil. Les prix viennent du Store (repli
// sur les prix de référence). Jamais affiché en détresse (aucune
// comparaison commerciale).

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
    final colonnes = <(String, String)>[
      ('Gratuit', '0 €'),
      ('1 consult.', _prix(kConsultationProductId, '1,99 €')),
      ('3 consult.', _prix(kPack3ConsultationsProductId, '4,99 €')),
      ('Premium', '$premium/mois'),
    ];
    const lignes = <(String, List<String>)>[
      ('Carte du jour, horoscope', ['oui', 'oui', 'oui', 'oui']),
      (
        'Questions Oui / Non',
        ['3 par jour', '3 par jour', '3 par jour', 'Sans limite'],
      ),
      ('Réponses de ton guide', ['3 offertes', '20', '60', '100 par mois']),
      (
        'Tirages écrits par ton guide',
        ['0,99 € l’unité', '1 offert', '3 offerts', '1 par jour chacun'],
      ),
      ('Engagement', ['Aucun', 'Aucun', 'Aucun', 'Résiliable']),
    ];
    TextStyle petit({bool fort = false, Color? couleur}) => AuryelText.body(
      fontSize: 11,
      height: 1.25,
      fontWeight: fort ? FontWeight.w600 : FontWeight.w400,
      color: couleur ?? AuryelColors.textSecondary,
    );
    Widget cellule(Widget enfant) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
      child: enfant,
    );
    return Container(
      key: const Key('tableau-tarifs'),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 6),
            child: Text(
              'Ce que tu as avec chaque formule',
              style: AuryelText.body(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.5),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(),
              3: FlexColumnWidth(),
              4: FlexColumnWidth(1.1),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: const TableBorder(
              horizontalInside: BorderSide(color: AuryelColors.glassBorder),
            ),
            children: [
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  for (final (titre, prix) in colonnes)
                    cellule(
                      Column(
                        children: [
                          Text(
                            titre,
                            textAlign: TextAlign.center,
                            style: petit(
                              fort: true,
                              couleur: titre == 'Premium'
                                  ? AuryelColors.goldLight
                                  : AuryelColors.textCream,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            prix,
                            textAlign: TextAlign.center,
                            style: petit(couleur: AuryelColors.goldLight),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              for (final (libelle, valeurs) in lignes)
                TableRow(
                  children: [
                    cellule(
                      Text(
                        libelle,
                        style: petit(couleur: AuryelColors.textCream),
                      ),
                    ),
                    for (var i = 0; i < valeurs.length; i++)
                      cellule(
                        Text(
                          valeurs[i],
                          textAlign: TextAlign.center,
                          style: petit(
                            fort: i == 3,
                            couleur: i == 3 ? AuryelColors.goldLight : null,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
            child: Text(
              'Les consultations achetées n’ont pas de date limite.',
              style: AuryelText.body(
                fontSize: 11.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
