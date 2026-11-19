// Affiche « Avis de recherche » (parcours « Je cherche l'amour »,
// 17/11/2026). Toute la mise en page est faite ici, en code : seul le portrait
// vient du générateur d'images. Format story 9:16, export 1080 × 1920.
// Style : vieille affiche sur papier ancien, encre bordeaux et or Auryel ;
// volontairement loin d'une alerte officielle (ni bandeau rouge, ni logo
// d'autorité). Mention en tout petit (décision de Nathanyel du 17/11) :
// « Portrait imaginé à titre indicatif ».

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analytics/jeux_mesure.dart';
import '../api/portrait_api.dart';
import '../config/app_mode.dart';
import '../data/portrait_store.dart';
import 'gold_button.dart';

import '../data/portrait_amour.dart';
import '../theme/auryel_theme.dart';
import 'explorer_share.dart';

const Color _nuitHaut = Color(0xFF33265A);
const Color _nuitMilieu = Color(0xFF151026);
const Color _nuitBas = Color(0xFF0A0814);
const Color _or = Color(0xFFD6B46A);
const Color _orClair = Color(0xFFF3DC9B);
const Color _creme = Color(0xFFF5ECD8);
const Color _encreNuit = Color(0xFF16112A);

String get kMentionPortrait => pourIphone(
  'Portrait imaginé à titre indicatif',
  'Portrait fictif, imaginé pour jouer',
);
String get kAccrocheAffiche => pourIphone(
  'Si tu te reconnais, le destin a peut-être quelque chose à nous dire…',
  'Si tu te reconnais, fais-moi signe…',
);

/// Lien Google Play suivi (installations venues de l'affiche).
String lienAffiche() => storeLink(
  playReferrer:
      'utm_source=share&utm_medium=affiche&utm_campaign=avis_de_recherche',
);

/// « Envoyer à quelqu'un » (18/11/2026) : la personne choisit elle-même son
/// contact dans WhatsApp, SMS, Instagram… (aucun accès aux contacts du
/// téléphone) ; l'affiche part avec ce message.
String texteEnvoiContact() =>
    'Regarde qui Auryel a imaginé pour moi… Et si c’était toi ? '
    'Crée le tien $kHashtagAuryel : ${lienAffiche()}';

String texteDePartage() =>
    'Mon avis de recherche amoureux. Crée le tien sur Auryel '
    '$kHashtagAuryel : ${lienAffiche()}';

class AvisDeRecherchePoster extends StatelessWidget {
  const AvisDeRecherchePoster({
    super.key,
    required this.fiche,
    this.photo,
    this.boundaryKey,
  });

  /// Signalement, accord (« RECHERCHÉE ») et numéro de dossier.
  final FicheAvis fiche;

  /// Portrait généré ; `null` -> silhouette « Son visage reste un mystère ».
  final Uint8List? photo;
  final GlobalKey? boundaryKey;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: boundaryKey,
    child: AspectRatio(
      aspectRatio: 1080 / 1920,
      child: FittedBox(
        child: SizedBox(width: 360, height: 640, child: _affiche()),
      ),
    ),
  );

  static TextStyle _sans(
    double taille, {
    FontWeight graisse = FontWeight.w600,
    Color couleur = Colors.white,
    double? espace,
    double? hauteur,
  }) => AuryelText.body(
    fontSize: taille,
    fontWeight: graisse,
    color: couleur,
    letterSpacing: espace,
    height: hauteur,
  );

  static TextStyle _serif(
    double taille, {
    int graisse = 700,
    Color couleur = Colors.white,
    double? espace,
    double? hauteur,
    bool italique = false,
  }) => AuryelText.displaySerif(
    fontSize: taille,
    weight: graisse,
    color: couleur,
    letterSpacing: espace,
    height: hauteur,
  ).copyWith(fontStyle: italique ? FontStyle.italic : FontStyle.normal);

  /// Texte doré en dégradé (titre).
  static Widget _dore(Widget enfant) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFFFFF1C7),
        Color(0xFFE8C77A),
        Color(0xFFB88A3A),
        _orClair,
      ],
      stops: [0, 0.45, 0.75, 1],
    ).createShader(r),
    child: enfant,
  );

  // Fiche façon « profil de rencontre » (demande de Nathanyel du 17/11/2026),
  // petits textes agrandis après la relecture visuelle du 17/11 (badge,
  // numéro, pastilles, « À PROPOS », mention), ronds réduits de 10 %.
  // aux couleurs Auryel (nuit et or), sans marque ni couleurs d'une appli
  // existante.
  Widget _affiche() => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: RadialGradient(
        center: Alignment(0, -1.1),
        radius: 1.25,
        colors: [_nuitHaut, _nuitMilieu, _nuitBas],
        stops: [0, 0.45, 1],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'AURYEL',
            textAlign: TextAlign.center,
            style: _sans(
              7.5,
              graisse: FontWeight.w700,
              couleur: _or,
              espace: 3.4,
            ),
          ),
          const SizedBox(height: 3),
          _dore(
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'AVIS DE RECHERCHE',
                key: const Key('affiche-titre'),
                style: _serif(31, espace: 0.6, hauteur: 1),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Je cherche mon amour idéal',
            textAlign: TextAlign.center,
            style: _serif(
              17,
              graisse: 500,
              couleur: _orClair,
              italique: true,
              hauteur: 1.1,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _carte()),
          const SizedBox(height: 10),
          Text(
            'À PROPOS',
            style: _sans(10, graisse: FontWeight.w700, couleur: _or, espace: 2),
          ),
          const SizedBox(height: 3),
          Text(
            '« $kAccrocheAffiche »',
            style: _serif(
              12.5,
              graisse: 600,
              couleur: const Color(0xFFE9DCBD),
              italique: true,
              hauteur: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _rond(
                31,
                const Icon(
                  Icons.close_rounded,
                  size: 13.5,
                  color: Color(0xFFB9B2C8),
                ),
              ),
              const SizedBox(width: 15),
              _rond(
                41,
                const Icon(Icons.favorite, size: 19, color: _encreNuit),
                plein: true,
              ),
              const SizedBox(width: 15),
              _rond(31, const Icon(Icons.star_rounded, size: 15, color: _or)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Crée ton avis de recherche sur Auryel',
            textAlign: TextAlign.center,
            style: _sans(10, graisse: FontWeight.w700, couleur: _creme),
          ),
          const SizedBox(height: 4),
          Text(
            kMentionPortrait,
            key: const Key('affiche-mention'),
            textAlign: TextAlign.center,
            style: _sans(
              8.5,
              graisse: FontWeight.w500,
              couleur: const Color(0xFFD5CFDF),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _rond(double taille, Widget icone, {bool plein = false}) => Container(
    width: taille,
    height: taille,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: plein ? null : _encreNuit,
      gradient: plein
          ? const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_orClair, Color(0xFFB88A3A)],
            )
          : null,
      border: plein
          ? null
          : Border.all(color: Colors.white.withValues(alpha: 0.25)),
      boxShadow: [
        if (plein)
          BoxShadow(color: _or.withValues(alpha: 0.25), spreadRadius: 3),
        const BoxShadow(
          color: Color(0x80000000),
          blurRadius: 8,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: icone,
  );

  Widget _carte() => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: _or.withValues(alpha: 0.6), width: 0.8),
      boxShadow: const [
        BoxShadow(
          color: Color(0x99000000),
          blurRadius: 26,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14.5),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null)
            Image.memory(
              photo!,
              key: const Key('affiche-photo'),
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.45),
              gaplessPlayback: true,
            )
          else
            _repli(),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x59000000),
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xEB080610),
                ],
                stops: [0, 0.14, 0.5, 0.9],
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 9,
            right: 9,
            child: Row(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  Expanded(
                    child: Container(
                      height: 2,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: i == 0 ? 1 : 0.35,
                        ),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                  if (i < 2) const SizedBox(width: 3),
                ],
              ],
            ),
          ),
          Positioned(
            top: 18,
            left: 9,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
              decoration: BoxDecoration(
                color: const Color(0x990D0A18),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _or.withValues(alpha: 0.7),
                  width: 0.6,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.favorite, size: 10, color: _or),
                  const SizedBox(width: 4),
                  Text(
                    pourIphone('Âme sœur probable · 98 %', 'Portrait fictif'),
                    style: _sans(
                      9.5,
                      graisse: FontWeight.w700,
                      couleur: _orClair,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 21,
            right: 10,
            child: Text(
              'N° ${fiche.dossier}',
              key: const Key('affiche-dossier'),
              style: _sans(
                9,
                couleur: Colors.white.withValues(alpha: 0.85),
                espace: 0.7,
              ),
            ),
          ),
          Positioned(left: 14, right: 14, bottom: 13, child: _infos()),
        ],
      ),
    ),
  );

  Widget _infos() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                fiche.inconnu,
                key: const Key('affiche-inconnu'),
                style: _serif(25, graisse: 700, hauteur: 1),
              ),
            ),
          ),
          if (fiche.ageCourt.isNotEmpty) ...[
            const SizedBox(width: 6),
            Text(
              fiche.ageCourt,
              style: _sans(17, graisse: FontWeight.w500, couleur: _creme),
            ),
          ],
          const SizedBox(width: 6),
          const Icon(Icons.verified, size: 14, color: _or),
        ],
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          const Icon(Icons.location_on, size: 9.5, color: _or),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Quelque part près de toi',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _sans(
                9.5,
                graisse: FontWeight.w500,
                couleur: const Color(0xFFE9E1D0),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        key: const Key('affiche-signalement'),
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final (i, p) in fiche.pastilles.indexed)
            _pastille(p, doree: i < 2),
        ],
      ),
    ],
  );

  Widget _pastille(String texte, {required bool doree}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.4),
    decoration: BoxDecoration(
      color: doree
          ? _or.withValues(alpha: 0.22)
          : Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: doree ? _or : Colors.white.withValues(alpha: 0.28),
        width: 0.6,
      ),
    ),
    child: Text(
      texte,
      style: _sans(
        9.1,
        couleur: doree ? const Color(0xFFFFE9B0) : Colors.white,
      ),
    ),
  );

  /// Sans portrait : silhouette, « Son visage reste un mystère ».
  Widget _repli() => Container(
    key: const Key('affiche-repli'),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A2145), Color(0xFF120E22)],
      ),
    ),
    alignment: const Alignment(0, -0.35),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person, size: 120, color: _or.withValues(alpha: 0.35)),
          Text(
            'SON VISAGE RESTE UN MYSTÈRE',
            style: _sans(
              7.5,
              graisse: FontWeight.w700,
              couleur: _or,
              espace: 1.6,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Enregistrer et partager l'affiche (jamais obligatoire).
class AffichePartage {
  /// PNG 1080 × 1920 de l'affiche affichée sous [cle].
  static Future<Uint8List?> image(GlobalKey cle) =>
      ExplorerSharePoster.capturePng(cle);

  /// Galerie du téléphone ; sur la web app, le partage du navigateur
  /// (qui propose aussi « Enregistrer »). `true` si c'est fait.
  static Future<bool> enregistrer(Uint8List png) async {
    if (kIsWeb) {
      await partager(png);
      return true;
    }
    try {
      if (!await Gal.hasPermission()) {
        if (!await Gal.requestPermission()) return false;
      }
      await Gal.putImageBytes(png, name: 'auryel-avis-de-recherche');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// [texte] : message d'accompagnement (par défaut celui du partage
  /// public ; « Envoyer à quelqu'un » passe un message personnel).
  static Future<void> partager(Uint8List png, {String? texte}) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: texte ?? texteDePartage(),
          files: [
            XFile.fromData(
              png,
              mimeType: 'image/png',
              name: 'auryel-avis-de-recherche.png',
            ),
          ],
        ),
      );
    } catch (_) {}
  }
}

/// Repartage dans la discussion (17/11/2026) : après la 1re réponse du guide,
/// une seule fois, jamais en détresse. Le portrait en retard est repris ici.
class RepartageAvis {
  static const String cleProposee = 'avis_de_recherche_repropose_v1';

  static Future<PortraitGarde?> aProposer({required bool detresse}) async {
    if (detresse) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(cleProposee) ?? false) return null;
      return await PortraitStore.lire();
    } catch (_) {
      return null;
    }
  }

  static Future<void> marquerProposee() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(cleProposee, true);
    } catch (_) {}
  }

  /// Portrait encore en préparation au moment du jeu : on redemande.
  static Future<PortraitGarde> completer(
    PortraitGarde garde, {
    required PortraitApi api,
    required String? installationId,
  }) async {
    final id = garde.id;
    if (!garde.enAttente || id == null || installationId == null) return garde;
    final e = await api.etat(id: id, installationId: installationId);
    if (e.statut == PortraitStatut.enCours) return garde;
    final maj = PortraitGarde(
      id: id,
      image: e.statut == PortraitStatut.pret ? e.image : null,
      fiche: garde.fiche,
    );
    await PortraitStore.garder(maj);
    return maj;
  }
}

/// Feuille « Ton avis de recherche » : l'affiche et « Partager ».
Future<void> ouvrirAvisAPartager(BuildContext context, PortraitGarde garde) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AuryelColors.backgroundDeep,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FeuilleAvis(garde: garde),
    );

class _FeuilleAvis extends StatefulWidget {
  const _FeuilleAvis({required this.garde});
  final PortraitGarde garde;

  @override
  State<_FeuilleAvis> createState() => _FeuilleAvisState();
}

class _FeuilleAvisState extends State<_FeuilleAvis> {
  final _cle = GlobalKey();
  bool _occupe = false;

  Future<void> _partager() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final png = await AffichePartage.image(_cle);
    if (png != null) {
      if (mounted) mesurerJeu(context, 'affiche_partagee_discussion');
      await AffichePartage.partager(png);
    }
    if (mounted) setState(() => _occupe = false);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.62,
            ),
            child: Center(
              child: AvisDeRecherchePoster(
                fiche: widget.garde.fiche,
                photo: widget.garde.image,
                boundaryKey: _cle,
              ),
            ),
          ),
          const SizedBox(height: 14),
          AuryelGoldButton(
            key: const Key('avis-partager'),
            label: _occupe ? 'Un instant…' : 'Partager mon avis de recherche',
            onTap: () => unawaited(_partager()),
          ),
          TextButton(
            key: const Key('avis-plus-tard'),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Plus tard',
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
