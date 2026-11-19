// Tableau des formules de l'onglet Tarifs (18/11/2026, Nathanyel) : un vrai
// tableau de comparaison, formules côte à côte, coches et chiffres, colonne
// Premium mise en avant. Trois colonnes (Gratuit, À l'unité, Premium) : à
// 360 dp, quatre formules côte à côte coupaient les mots. Le pack de 3 est
// rappelé sous le tableau. Les prix viennent du Store (repli sur les prix de
// référence). Jamais affiché en détresse (aucune comparaison commerciale).

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../data/purchase.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import '../config/app_mode.dart';

/// Valeur d'une case : oui (coche), non (tiret) ou un court texte.
sealed class _Case {
  const _Case();
}

class _Oui extends _Case {
  const _Oui();
}

class _Non extends _Case {
  const _Non();
}

class _Texte extends _Case {
  const _Texte(this.texte);
  final String texte;
}

class TableauTarifs extends StatelessWidget {
  const TableauTarifs({super.key, required this.controller});

  final PurchaseController controller;

  /// Index de la colonne Premium (mise en avant).
  static const _premium = 2;

  String _prix(String id, String repli) {
    final p = controller.packProduct(id)?.price.trim();
    return (p == null || p.isEmpty) ? repli : p;
  }

  @override
  Widget build(BuildContext context) {
    final premium = controller.offreMensuelle?.prixMensuel ?? '6,99 €';
    final colonnes = <(String, String)>[
      ('Gratuit', '0 €'),
      ('À l’unité', _prix(kConsultationProductId, '1,99 €')),
      ('Premium', '$premium\npar mois'),
    ];
    final pack = _prix(kPack3ConsultationsProductId, '4,99 €');
    final lignes = <(String, List<_Case>)>[
      (
        pourIphone('Carte du jour et horoscope', 'Carte du jour'),
        [_Oui(), _Oui(), _Oui()],
      ),
      if (tirageVisible('oui_non'))
        (
          'Questions Oui / Non',
          [_Texte('3 par jour'), _Texte('3 par jour'), _Texte('Sans limite')],
        ),
      (
        coachText('Réponses de ton guide'),
        [_Texte('3 offertes'), _Texte('20 réponses'), _Texte('100 par mois')],
      ),
      (
        pourIphone(
          'Tirages écrits par ton guide',
          'Expériences écrites par ton coach',
        ),
        [
          _Texte('0,99 € l’un'),
          _Texte(pourIphone('1 tirage offert', '1 expérience offerte')),
          _Texte('1 par jour chacun'),
        ],
      ),
      ('Sans date limite', [_Non(), _Oui(), _Non()]),
      ('Sans engagement', [_Oui(), _Oui(), _Oui()]),
    ];

    Widget valeur(_Case c, bool premiumCol) => switch (c) {
      _Oui() => PhosphorIcon(
        PhosphorIconsBold.check,
        size: 16,
        color: premiumCol ? AuryelColors.goldLight : AuryelColors.textCream,
      ),
      _Non() => const PhosphorIcon(
        PhosphorIconsRegular.minus,
        size: 14,
        color: AuryelColors.textMuted,
      ),
      _Texte(:final texte) => Text(
        texte,
        textAlign: TextAlign.center,
        style: AuryelText.body(
          fontSize: 12,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: premiumCol ? AuryelColors.goldLight : AuryelColors.textCream,
        ),
      ),
    };

    Widget cellule(Widget enfant, {bool premiumCol = false}) => Container(
      color: premiumCol ? AuryelColors.gold.withValues(alpha: 0.08) : null,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      alignment: Alignment.center,
      child: enfant,
    );

    return Container(
      key: const Key('tableau-tarifs'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Compare les formules',
            style: AuryelText.displaySerif(fontSize: 22),
          ),
          const SizedBox(height: 2),
          Text(
            'Ce que tu as avec chacune, en un coup d’œil.',
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.5),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(1.15),
              3: FlexColumnWidth(1.15),
            },
            defaultVerticalAlignment:
                TableCellVerticalAlignment.intrinsicHeight,
            border: const TableBorder(
              horizontalInside: BorderSide(color: AuryelColors.glassBorder),
            ),
            children: [
              TableRow(
                children: [
                  const SizedBox.shrink(),
                  for (var i = 0; i < colonnes.length; i++)
                    cellule(
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            colonnes[i].$1,
                            textAlign: TextAlign.center,
                            style: AuryelText.body(
                              fontSize: 12.5,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              color: i == _premium
                                  ? AuryelColors.goldLight
                                  : AuryelColors.textCream,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            colonnes[i].$2,
                            textAlign: TextAlign.center,
                            style: AuryelText.body(
                              fontSize: 11.5,
                              height: 1.15,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                        ],
                      ),
                      premiumCol: i == _premium,
                    ),
                ],
              ),
              for (final (libelle, cases) in lignes)
                TableRow(
                  key: ValueKey('tableau-$libelle'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 6, 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          libelle,
                          style: AuryelText.body(
                            fontSize: 12.5,
                            height: 1.25,
                            color: AuryelColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    for (var i = 0; i < cases.length; i++)
                      cellule(
                        valeur(cases[i], i == _premium),
                        premiumCol: i == _premium,
                      ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'À l’unité : 1 consultation de 20 réponses. Pack de 3 '
            'consultations : $pack pour 60 réponses et 3 '
            '${pourIphone('tirages offerts', 'expériences offertes')}.',
            key: const Key('tableau-pack'),
            style: AuryelText.body(
              fontSize: 12,
              height: 1.4,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
