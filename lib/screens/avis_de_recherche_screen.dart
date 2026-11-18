import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../api/avis_compte_api.dart';
import '../api/portrait_api.dart';
import '../data/portrait_amour.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/achat_tirage.dart';
import '../widgets/avis_de_recherche.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';

/// Avis de recherche depuis l'onglet Tirages (18/11/2026, Nathanyel).
/// 3 questions (qui, quel âge, un détail), le portrait imaginé par le
/// serveur, puis l'affiche à partager, envoyer à quelqu'un ou enregistrer.
/// Le 1er avis du compte est gratuit ; ensuite 1 tirage (0,99 €) ou 1 par
/// jour avec Premium (décidé par le serveur).
class AvisDeRechercheScreen extends StatefulWidget {
  const AvisDeRechercheScreen({
    super.key,
    this.api,
    this.attente,
    this.idInitial,
    this.demandeInitiale,
  });

  /// Avis fait sur la page web (18/11/2026) : on attend son portrait puis
  /// on affiche l'affiche, sans reposer les questions.
  final String? idInitial;
  final DemandePortrait? demandeInitiale;

  /// Injectés par les tests.
  final AvisCompteApi? api;
  final Duration? attente;

  @override
  State<AvisDeRechercheScreen> createState() => _AvisDeRechercheScreenState();
}

enum _Etape { sexe, age, detail, attente, affiche, erreur }

class _AvisDeRechercheScreenState extends State<AvisDeRechercheScreen> {
  late final AvisCompteApi _api = widget.api ?? AvisCompteApi();
  final _cleAffiche = GlobalKey();
  _Etape _etape = _Etape.sexe;
  String? _sexe;
  String? _age;
  String? _detail;
  String? _id;
  Uint8List? _photo;
  String _erreur = '';
  bool _occupe = false;

  DemandePortrait get _demande =>
      DemandePortrait(sexe: _sexe!, age: _age!, detail: _detail!);

  @override
  void initState() {
    super.initState();
    final id = widget.idInitial;
    final d = widget.demandeInitiale;
    if (id != null && d != null) {
      _sexe = d.sexe;
      _age = d.age;
      _detail = d.detail;
      _id = id;
      _etape = _Etape.attente;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final jeton = await _jeton();
        if (!mounted) return;
        if (jeton == null) {
          _echouer('Reconnecte-toi pour voir ton avis de recherche.');
          return;
        }
        await _attendre(jeton, id);
      });
    }
  }

  Future<String?> _jeton() async {
    final auth = AuthScope.maybeOf(context);
    final t = await auth?.currentToken();
    return (t == null || t.isEmpty) ? null : t;
  }

  Future<void> _lancer({bool apresAchat = false}) async {
    setState(() => _etape = _Etape.attente);
    final jeton = await _jeton();
    if (!mounted) return;
    if (jeton == null) {
      return _echouer('Reconnecte-toi pour créer ton avis de recherche.');
    }
    final r = await _api.creer(bearer: jeton, demande: _demande);
    if (!mounted) return;
    switch (r.refus) {
      case AvisRefus.achatRequis:
        if (apresAchat) {
          return _echouer('Ton achat n’est pas encore validé. Réessaie.');
        }
        final achete = await ouvrirAchatTirage(
          context,
          experienceType: 'avis_recherche',
        );
        if (!mounted) return;
        if (achete) return _lancer(apresAchat: true);
        setState(() => _etape = _Etape.detail);
        return;
      case AvisRefus.dejaFaitAujourdhui:
        return _echouer(
          'Tu as déjà fait ton avis de recherche aujourd’hui. Reviens demain.',
        );
      case AvisRefus.indisponible:
        return _echouer(
          'L’avis de recherche est indisponible pour le moment. Réessaie '
          'plus tard.',
        );
      case AvisRefus.aucun:
        break;
    }
    final id = r.etat.id;
    if (id == null) {
      return _echouer('L’avis de recherche est indisponible pour le moment.');
    }
    _id = id;
    unawaited(ConsultationScope.maybeOf(context)?.refresh());
    await _attendre(jeton, id);
  }

  Future<void> _attendre(String jeton, String id) async {
    final pas = widget.attente ?? const Duration(seconds: 2);
    for (var i = 0; i < 40; i++) {
      final e = await _api.etat(bearer: jeton, id: id);
      if (!mounted) return;
      if (e.statut == PortraitStatut.pret && e.image != null) {
        setState(() {
          _photo = e.image;
          _etape = _Etape.affiche;
        });
        return;
      }
      if (e.fini) {
        unawaited(ConsultationScope.maybeOf(context)?.refresh());
        return _echouer(
          'Le portrait n’a pas pu être créé. Si tu avais payé, ton tirage '
          't’a été rendu.',
        );
      }
      await Future<void>.delayed(pas);
      if (!mounted) return;
    }
    _echouer('Le portrait prend plus de temps que prévu. Réessaie plus tard.');
  }

  void _echouer(String message) {
    if (!mounted) return;
    setState(() {
      _erreur = message;
      _etape = _Etape.erreur;
    });
  }

  Future<void> _avecImage(Future<void> Function(Uint8List) action) async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final png = await AffichePartage.image(_cleAffiche);
    if (png != null) await action(png);
    if (mounted) setState(() => _occupe = false);
  }

  Future<void> _enregistrer() => _avecImage((png) async {
    final ok = await AffichePartage.enregistrer(png);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Ton avis de recherche est dans ta galerie.'
              : 'Impossible d’enregistrer l’image.',
        ),
      ),
    );
  });

  Future<void> _supprimer() async {
    final jeton = await _jeton();
    final id = _id;
    if (jeton == null || id == null) return;
    await _api.supprimer(bearer: jeton, id: id);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _signaler() async {
    final jeton = await _jeton();
    final id = _id;
    if (jeton == null || id == null) return;
    await _api.signaler(bearer: jeton, id: id, raison: 'autre');
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Merci, ton signalement est envoyé.')),
    );
    Navigator.of(context).maybePop();
  }

  Widget _question(
    String titre,
    List<OptionPortrait> options,
    void Function(String) choisir,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(titre, style: AuryelText.displaySerif(fontSize: 28)),
      const SizedBox(height: 18),
      for (final o in options)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton(
            key: Key('avis-option-${o.id}'),
            onPressed: () => choisir(o.id),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: const BorderSide(color: AuryelColors.hairlineGold),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(26),
              ),
            ),
            child: Text(
              o.label,
              style: AuryelText.body(
                fontSize: 15.5,
                color: AuryelColors.textCream,
              ),
            ),
          ),
        ),
    ],
  );

  Widget _contenu() {
    switch (_etape) {
      case _Etape.sexe:
        return _question(
          kPortraitQuestionSexe,
          kPortraitSexes,
          (id) => setState(() {
            _sexe = id;
            _etape = _Etape.age;
          }),
        );
      case _Etape.age:
        return _question(
          kPortraitQuestionAge,
          kPortraitAges,
          (id) => setState(() {
            _age = id;
            _etape = _Etape.detail;
          }),
        );
      case _Etape.detail:
        return _question(kPortraitQuestionDetail, detailsPour(_sexe!), (id) {
          setState(() => _detail = id);
          unawaited(_lancer());
        });
      case _Etape.attente:
        return Column(
          key: const Key('avis-attente'),
          children: [
            const SizedBox(height: 60),
            const CircularProgressIndicator(color: AuryelColors.goldLight),
            const SizedBox(height: 24),
            Text(
              'Je dessine le visage que tu imagines…',
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(fontSize: 24),
            ),
            const SizedBox(height: 8),
            Text(
              'Quelques secondes.',
              style: AuryelText.body(color: AuryelColors.textMuted),
            ),
          ],
        );
      case _Etape.erreur:
        return Column(
          key: const Key('avis-erreur'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 40),
            Text(
              _erreur,
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 16,
                color: AuryelColors.textCream,
              ),
            ),
            const SizedBox(height: 24),
            AuryelGoldButton(
              label: 'Retour aux tirages',
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ],
        );
      case _Etape.affiche:
        final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
        return Column(
          key: const Key('avis-affiche'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox(
                width: 300,
                child: AvisDeRecherchePoster(
                  fiche: FicheAvis.depuis(_demande),
                  photo: _photo,
                  boundaryKey: _cleAffiche,
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (!detresse) ...[
              AuryelGoldButton(
                key: const Key('avis-partager'),
                label: _occupe ? 'Préparation…' : 'Partager',
                onTap: () => _avecImage(AffichePartage.partager),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('avis-envoyer'),
                onPressed: () => _avecImage(
                  (png) =>
                      AffichePartage.partager(png, texte: texteEnvoiContact()),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  side: const BorderSide(color: AuryelColors.hairlineGold),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
                icon: const PhosphorIcon(
                  PhosphorIconsLight.paperPlaneTilt,
                  size: 18,
                  color: AuryelColors.goldLight,
                ),
                label: Text(
                  'Envoyer à quelqu’un',
                  style: AuryelText.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tu choisis toi-même la personne dans WhatsApp, tes messages '
                'ou Instagram.',
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 12,
                  color: AuryelColors.textMuted,
                ),
              ),
            ],
            TextButton(
              key: const Key('avis-enregistrer'),
              onPressed: _enregistrer,
              child: Text(
                'Enregistrer dans ma galerie',
                style: AuryelText.body(color: AuryelColors.goldLight),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  key: const Key('avis-signaler'),
                  onPressed: _signaler,
                  child: Text(
                    'Signaler',
                    style: AuryelText.body(
                      fontSize: 12.5,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('avis-supprimer'),
                  onPressed: _supprimer,
                  child: Text(
                    'Supprimer',
                    style: AuryelText.body(
                      fontSize: 12.5,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AuryelColors.backgroundDeep,
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    body: Stack(
      children: [
        const Positioned.fill(child: NightSkyBackground()),
        SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              Text(
                'AURYEL · AVIS DE RECHERCHE',
                style: AuryelText.overline(color: AuryelColors.goldLight)
                    .copyWith(fontSize: 10, letterSpacing: 2.6),
              ),
              const SizedBox(height: 10),
              _contenu(),
            ],
          ),
        ),
      ],
    ),
  );
}
