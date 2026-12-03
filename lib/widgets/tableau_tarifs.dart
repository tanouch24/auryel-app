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
  const TableauTarifs({
    super.key,
    required this.controller,
    this.isPremium = false,
    this.onGratuit,
    this.onExperiences,
  });

  final PurchaseController controller;

  /// Premium déjà actif : la colonne Premium affiche « Ton offre ».
  final bool isPremium;

  /// Bouton « Commencer » de la colonne Gratuit (ex. ouvrir Consultation).
  /// `null` : pas de bouton.
  final VoidCallback? onGratuit;

  /// Bouton « Choisir » de la ligne « une expérience à 0,99 € » (ouvre
  /// l'onglet des expériences). `null` : pas de bouton.
  final VoidCallback? onExperiences;

  /// Index de la colonne Premium (mise en avant).
  static const _premium = 2;

  /// Prix du magasin, ou `null` s'il n'a pas répondu (audit C44,
  /// 02/12/2026) : plus aucun montant de repli écrit en dur, qui pourrait
  /// être faux (devise, pays, prix changé). Sans prix, l'achat est grisé.
  String? _prix(String id) {
    final p = controller.packProduct(id)?.price.trim();
    return (p == null || p.isEmpty) ? null : p;
  }

  /// Colonnes étroites : un tiret plutôt qu'un montant inventé.
  static const _sansPrix = '—';

  @override
  Widget build(BuildContext context) {
    final offre = controller.offreMensuelle;
    final premium = offre?.prixMensuel;
    final premierMois = offre?.prixPremierMois;
    final unite = _prix(kConsultationProductId) ?? _sansPrix;
    // 19/11/2026 (Nathanyel) : les noms en haut, le prix et un bouton
    // cliquable en bas de chaque colonne.
    final colonnes = <String>['Gratuit', 'À l’unité', 'Premium'];
    final s = controller.extraHourState;
    final occupe =
        s == ExtraHourPurchaseState.purchasing ||
        s == ExtraHourPurchaseState.pendingStore ||
        s == ExtraHourPurchaseState.verifying;
    final uniteAchetable =
        controller.packProduct(kConsultationProductId) != null && !occupe;
    final pack =
        _prix(kPack3ConsultationsProductId) ?? kPrixMagasinIndisponible;
    final lignes = <(String, List<_Case>)>[
      (
        pourIphone('Carte du jour et horoscope', 'Carte du jour'),
        [_Oui(), _Oui(), _Oui()],
      ),
      if (tirageVisible('oui_non'))
        (
          'Questions Oui / Non',
          [_Texte('1 par jour'), _Texte('1 par jour'), _Texte('1 par jour')],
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
          _Texte(
            _prix(kTirageProductId) == null
                ? 'À l’unité'
                : '${_prix(kTirageProductId)} l’un',
          ),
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
                      Text(
                        colonnes[i],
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
              TableRow(
                key: const ValueKey('tableau-prix'),
                children: [
                  const SizedBox.shrink(),
                  TableCell(
                    verticalAlignment: TableCellVerticalAlignment.bottom,
                    child: cellule(
                      _PiedColonne(
                        cle: 'tableau-gratuit',
                        prix: 'Offert',
                        detail: coachText('3 réponses offertes'),
                        label: onGratuit == null ? null : 'Essayer',
                        onTap: onGratuit,
                      ),
                    ),
                  ),
                  TableCell(
                    verticalAlignment: TableCellVerticalAlignment.bottom,
                    child: cellule(
                      _PiedColonne(
                        cle: 'tableau-unite',
                        prix: unite,
                        detail: '20 réponses',
                        label: occupe ? '…' : 'Acheter',
                        onTap: uniteAchetable
                            ? () => controller.buyConsumable(
                                kConsultationProductId,
                              )
                            : null,
                      ),
                    ),
                  ),
                  TableCell(
                    verticalAlignment: TableCellVerticalAlignment.bottom,
                    child: cellule(
                      _PiedColonne(
                        cle: 'tableau-premium',
                        prix: premierMois ?? premium ?? _sansPrix,
                        detail: premierMois != null && premium != null
                            ? 'le 1er mois, puis $premium/mois'
                            : 'par mois',
                        label: isPremium ? 'Ton offre' : 'S’abonner',
                        principal: true,
                        onTap: !isPremium && controller.canBuy
                            ? controller.buyPremium
                            : null,
                      ),
                      premiumCol: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 19/11/2026 (Nathanyel) : l'expérience à 0,99 € et le pack, avec
          // leur prix et un bouton.
          _LigneAchat(
            cle: 'tableau-experience',
            titre: pourIphone(
              'Un tirage à l’unité',
              'Une expérience à l’unité',
            ),
            detail: pourIphone(
              'Écrit par ton guide, sans abonnement',
              'Écrite par ton coach, sans abonnement',
            ),
            prix: _prix(kTirageProductId) ?? kPrixMagasinIndisponible,
            label: 'Choisir',
            onTap: onExperiences,
          ),
          const SizedBox(height: 8),
          _LigneAchat(
            cle: 'tableau-pack',
            titre: 'Pack 3 consultations',
            detail:
                '60 réponses et 3 '
                '${pourIphone('tirages offerts', 'expériences offertes')}',
            prix: pack,
            label: 'Acheter',
            onTap:
                controller.packProduct(kPack3ConsultationsProductId) != null &&
                    !occupe
                ? () => controller.buyConsumable(kPack3ConsultationsProductId)
                : null,
          ),
        ],
      ),
    );
  }
}

/// Bas de colonne : le prix, un court détail et un bouton cliquable.
class _PiedColonne extends StatelessWidget {
  const _PiedColonne({
    required this.cle,
    required this.prix,
    this.detail,
    this.label,
    this.onTap,
    this.principal = false,
  });

  final String cle;
  final String prix;
  final String? detail;
  final String? label;
  final VoidCallback? onTap;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final actif = onTap != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          prix,
          key: Key('$cle-prix'),
          textAlign: TextAlign.center,
          style: AuryelText.displaySerif(
            fontSize: 18,
            color: AuryelColors.goldLight,
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 2),
          Text(
            detail!,
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 10.5,
              height: 1.2,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
        if (label != null) ...[
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('$cle-bouton'),
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: principal && actif
                      ? const LinearGradient(
                          colors: [Color(0xFFE2C27A), Color(0xFFB8913F)],
                        )
                      : null,
                  border: Border.all(
                    color: actif
                        ? AuryelColors.goldLight
                        : AuryelColors.glassBorder,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label!,
                    style: AuryelText.body(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: principal && actif
                          ? const Color(0xFF1A1226)
                          : actif
                          ? AuryelColors.goldLight
                          : AuryelColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Achat sous le tableau : titre, détail, prix et bouton.
class _LigneAchat extends StatelessWidget {
  const _LigneAchat({
    required this.cle,
    required this.titre,
    required this.detail,
    required this.prix,
    required this.label,
    this.onTap,
  });

  final String cle;
  final String titre;
  final String detail;
  final String prix;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final actif = onTap != null;
    return Container(
      key: Key(cle),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titre,
                  style: AuryelText.body(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.textCream,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: AuryelText.body(
                    fontSize: 11.5,
                    height: 1.25,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 03/12/2026 : largeur bornée. Sans prix du magasin, le texte de
          // repli (long) écrasait le titre, coupé lettre par lettre.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 92),
            child: Text(
              prix,
              key: Key('$cle-prix'),
              textAlign: TextAlign.right,
              style: AuryelText.displaySerif(
                fontSize: prix == kPrixMagasinIndisponible ? 13.5 : 18,
                height: 1.15,
                color: AuryelColors.goldLight,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('$cle-bouton'),
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: actif
                        ? AuryelColors.goldLight
                        : AuryelColors.glassBorder,
                  ),
                ),
                child: Text(
                  label,
                  style: AuryelText.body(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: actif
                        ? AuryelColors.goldLight
                        : AuryelColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
