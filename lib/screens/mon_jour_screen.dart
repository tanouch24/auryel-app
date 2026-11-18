import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/rewards_api.dart' show SkyToday;
import '../data/consultation_recap.dart';
import '../data/content_repository.dart';
import '../data/daily_thought.dart';
import '../data/tirages_du_jour.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/advisors_carousel.dart' show kAdvisors;
import '../widgets/daily_message_sheet.dart' show showTodayThoughtSheet;
import '../widgets/home_sky_card.dart' show SkyLoader;
import '../widgets/main_nav_scope.dart';
import '../widgets/premium_decor.dart';
import 'dashboard_screen.dart';
import 'journal_screen.dart';
import 'yes_no_screen.dart';
import '../widgets/icones_gravees.dart';
import '../config/app_mode.dart';

/// Onglet central « Mon jour » (18/11/2026, Nathanyel) : tout ce que la
/// personne a pour aujourd'hui, au même endroit.
/// - son horoscope et son mot du jour (la notification du matin ouvre ici) ;
/// - ce à quoi elle a droit : réponses de son guide, tirages, gratuits du jour ;
/// - ce qu'elle a déjà fait aujourd'hui ;
/// - le récap de ses dernières discussions (« Ce qu'on retient »).
class MonJourScreen extends StatefulWidget {
  const MonJourScreen({super.key, this.skyLoader, this.thoughtLoader});

  /// Injectés par les tests.
  final SkyLoader? skyLoader;
  final Future<DailyThought?> Function()? thoughtLoader;

  @override
  State<MonJourScreen> createState() => _MonJourScreenState();
}

class _MonJourScreenState extends State<MonJourScreen> {
  DailyThought? _pensee;
  SkyToday? _ciel;
  bool _cielCharge = false;
  bool _carteFaite = false;
  int _ouiNonFaits = 0;
  List<ConsultationRecap>? _recaps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_charger());
    });
  }

  int? _ongletPrecedent;

  /// 18/11/2026 (test sur téléphone) : à chaque retour sur l'onglet, les
  /// compteurs (Oui / Non, carte du jour, discussions) sont relus ; sinon
  /// ils restaient ceux de l'ouverture de l'appli.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onglet = MainNavScope.maybeOf(context)?.currentIndex;
    final retour =
        onglet == kTabMonJour &&
        _ongletPrecedent != null &&
        _ongletPrecedent != kTabMonJour;
    _ongletPrecedent = onglet;
    if (retour) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_charger());
      });
    }
  }

  /// Horoscope du jour (texte complet), `GET /api/app/sky/today`.
  Future<SkyToday?> _cielDuJour() async {
    final injecte = widget.skyLoader;
    if (injecte != null) return injecte();
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null || !auth.isSignedIn) return null;
    try {
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return null;
      return await api.getSkyToday(token);
    } catch (_) {
      return null;
    }
  }

  Future<DailyThought?> _penseeDuJour() async {
    final injecte = widget.thoughtLoader;
    if (injecte != null) return injecte();
    final content = ContentScope.maybeOf(context);
    final now = DateTime.now();
    try {
      return await (content != null
          ? content.thoughtFor(now)
          : DailyThoughtRepository().thoughtFor(now));
    } catch (_) {
      return null;
    }
  }

  /// [actualiser] : geste « tirer pour actualiser » (relit aussi le solde).
  /// Au démarrage, le solde vient déjà du chargement de l'appli.
  Future<void> _charger({bool actualiser = false}) async {
    final consultation = ConsultationScope.maybeOf(context);
    final resultats = await Future.wait<Object?>([
      _penseeDuJour(),
      _cielDuJour(),
      TiragesDuJour.fait(TiragesDuJour.carteDuJour),
      YesNoQuota.faitesAujourdhui(),
      consultation?.journal() ?? Future<List<ConsultationRecap>?>.value(),
    ]);
    if (!mounted) return;
    setState(() {
      _pensee = resultats[0] as DailyThought?;
      _ciel = resultats[1] as SkyToday?;
      _cielCharge = true;
      _carteFaite = resultats[2]! as bool;
      _ouiNonFaits = resultats[3]! as int;
      _recaps = resultats[4] as List<ConsultationRecap>?;
    });
    if (actualiser) unawaited(consultation?.refresh());
  }

  void _aller(int onglet) => MainNavScope.maybeOf(context)?.goToTab(onglet);

  String _date() {
    const jours = [
      'lundi',
      'mardi',
      'mercredi',
      'jeudi',
      'vendredi',
      'samedi',
      'dimanche',
    ];
    const mois = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    final d = DateTime.now();
    return '${jours[d.weekday - 1]} ${d.day} ${mois[d.month - 1]}';
  }

  static String _guide(String advisorId) {
    for (final a in kAdvisors) {
      if (a.guideKey == advisorId) return a.name;
    }
    return coachText('Ton guide');
  }

  @override
  Widget build(BuildContext context) {
    final consultation = ConsultationScope.maybeOf(context);
    final temps = consultation?.time;
    final premium = consultation?.quota?.isPremium ?? false;
    final reponses = temps?.repliesTotal ?? 0;
    final tirages = temps?.tirageCredits ?? 0;
    final ouiNonRestants = premium ? null : kYesNoParJour - _ouiNonFaits;
    final detresse = consultation?.distress ?? false;
    final recaps = (_recaps ?? const <ConsultationRecap>[]).take(3).toList();
    return Container(
      key: const Key('mon-jour-screen'),
      decoration: const BoxDecoration(
        gradient: AuryelColors.backgroundGradient,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () => _charger(actualiser: true),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mon jour',
                              style: AuryelText.displaySerif(fontSize: 34),
                            ),
                            Text(
                              _date(),
                              style: AuryelText.quote(fontSize: 16),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('mon-jour-compte'),
                        tooltip: 'Mon compte',
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DashboardScreen(),
                          ),
                        ),
                        icon: const IconeGravee(
                          IconeAuryel.profil,
                          taille: 28,
                          couleur: AuryelColors.goldLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const _Titre('TON HOROSCOPE'),
                  const SizedBox(height: 8),
                  _Carte(
                    cle: 'mon-jour-horoscope',
                    enfant: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if ((_ciel?.sign ?? '').isNotEmpty)
                          Text(
                            _ciel!.sign!,
                            style: AuryelText.displaySerif(fontSize: 22),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          (_ciel?.horoscope ?? '').trim().isNotEmpty
                              ? _ciel!.horoscope!.trim()
                              : !_cielCharge
                              ? 'Ton horoscope arrive…'
                              : (_ciel?.sign ?? '').isNotEmpty
                              ? 'Ton horoscope n’est pas encore prêt. Tire '
                                    'l’écran vers le bas pour réessayer.'
                              : 'Ajoute ta date de naissance dans ton profil '
                                    'pour recevoir ton horoscope.',
                          style: AuryelText.body(
                            fontSize: 14.5,
                            height: 1.5,
                            color: AuryelColors.textCream,
                          ),
                        ),
                        if (_ciel?.moonLabel != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _ciel!.moonLabel!,
                            style: AuryelText.body(
                              fontSize: 12.5,
                              color: AuryelColors.goldLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const _Titre('TON MOT DU JOUR'),
                  const SizedBox(height: 8),
                  _Carte(
                    cle: 'mon-jour-mot',
                    enfant: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pensee == null
                              ? 'Ton mot du jour arrive…'
                              : '« ${_pensee!.phrase} »',
                          style: AuryelText.displaySerif(
                            fontSize: 20,
                            height: 1.25,
                          ),
                        ),
                        if (_pensee != null &&
                            _pensee!.interpretation.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            _pensee!.interpretation,
                            style: AuryelText.body(
                              fontSize: 14,
                              height: 1.5,
                              color: AuryelColors.textSecondary,
                            ),
                          ),
                        ],
                        if (_pensee != null && !detresse) ...[
                          const SizedBox(height: 10),
                          TextButton.icon(
                            key: const Key('mon-jour-partager-mot'),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () => showTodayThoughtSheet(context),
                            icon: const IconeGravee(
                              IconeAuryel.partager,
                              taille: 18,
                              couleur: AuryelColors.goldLight,
                            ),
                            label: Text(
                              'Partager mon mot du jour',
                              style: AuryelText.body(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const _Titre('CE QUE TU AS'),
                  const SizedBox(height: 8),
                  _Carte(
                    cle: 'mon-jour-droits',
                    enfant: Column(
                      children: [
                        _Ligne(
                          cle: 'mon-jour-reponses',
                          libelle: coachText('Réponses de ton guide'),
                          valeur: '$reponses',
                          onTap: () => _aller(kTabConsultation),
                        ),
                        _Ligne(
                          cle: 'mon-jour-tirages',
                          libelle: premium
                              ? coachText('Tirages écrits par ton guide')
                              : 'Tirages disponibles',
                          valeur: premium ? '1 par jour' : '$tirages',
                          onTap: () => _aller(kTabExplorer),
                        ),
                        _Ligne(
                          cle: 'mon-jour-oui-non',
                          libelle: 'Questions Oui / Non aujourd’hui',
                          valeur: ouiNonRestants == null
                              ? 'Sans limite'
                              : '$ouiNonRestants',
                          onTap: () => _aller(kTabExplorer),
                        ),
                        _Ligne(
                          cle: 'mon-jour-carte',
                          libelle: 'Carte du jour',
                          valeur: _carteFaite ? 'Tirée' : 'À tirer',
                          onTap: () => _aller(kTabExplorer),
                          derniere: true,
                        ),
                        if (!premium && !detresse) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              key: const Key('mon-jour-formules'),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => _aller(kTabTarifs),
                              child: Text(
                                'Voir les formules →',
                                style: AuryelText.body(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AuryelColors.goldLight,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const _Titre('TES DISCUSSIONS'),
                  const SizedBox(height: 8),
                  if (recaps.isEmpty)
                    _Carte(
                      cle: 'mon-jour-discussions-vide',
                      enfant: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _recaps == null
                                ? 'Chargement de tes discussions…'
                                : coachText(
                                    'Tu n’as pas encore de discussion avec ton '
                                    'guide. Ce que vous retiendrez ensemble '
                                    'apparaîtra ici.',
                                  ),
                            style: AuryelText.body(
                              fontSize: 14,
                              height: 1.45,
                              color: AuryelColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            onPressed: () => _aller(kTabConsultation),
                            child: Text(
                              coachText('Parler à mon guide →'),
                              style: AuryelText.body(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AuryelColors.goldLight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    for (final r in recaps)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _Carte(
                          cle: 'mon-jour-recap-${r.id}',
                          enfant: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_guide(r.advisorId)} · ${r.day}',
                                style: AuryelText.overline(
                                  color: AuryelColors.goldLight,
                                ).copyWith(fontSize: 10, letterSpacing: 1.6),
                              ),
                              const SizedBox(height: 6),
                              for (final p in r.points.take(3))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '·  $p',
                                    style: AuryelText.body(
                                      fontSize: 13.5,
                                      height: 1.45,
                                      color: AuryelColors.textCream,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    TextButton(
                      key: const Key('mon-jour-journal'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const JournalScreen(),
                        ),
                      ),
                      child: Text(
                        'Voir tout ce qu’on a retenu →',
                        style: AuryelText.body(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: AuryelColors.goldLight,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Titre extends StatelessWidget {
  const _Titre(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) => Text(
    texte,
    style: AuryelText.overline(color: AuryelColors.goldLight)
        .copyWith(fontSize: 10.5, letterSpacing: 2.4),
  );
}

class _Carte extends StatelessWidget {
  const _Carte({required this.cle, required this.enfant});

  final String cle;
  final Widget enfant;

  @override
  Widget build(BuildContext context) => Container(
    key: Key(cle),
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: enfant,
  );
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.cle,
    required this.libelle,
    required this.valeur,
    required this.onTap,
    this.derniere = false,
  });

  final String cle;
  final String libelle;
  final String valeur;
  final VoidCallback onTap;
  final bool derniere;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Key(cle),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: derniere
            ? null
            : const Border(bottom: BorderSide(color: AuryelColors.glassBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              libelle,
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
          Text(
            valeur,
            style: AuryelText.body(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(width: 6),
          const PhosphorIcon(
            PhosphorIconsRegular.caretRight,
            size: 14,
            color: AuryelColors.textMuted,
          ),
        ],
      ),
    ),
  );
}
