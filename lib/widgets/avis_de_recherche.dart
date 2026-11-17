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

import '../data/portrait_amour.dart';
import '../theme/auryel_theme.dart';
import 'explorer_share.dart';

const Color _papier = Color(0xFFF7F4EE);
const Color _encre = Color(0xFF141414);
const Color _rouge = Color(0xFFB3261E);
const Color _gris = Color(0xFF6B6B6B);
const Color _filetGris = Color(0xFFCFCAC0);

const String kMentionPortrait = 'Portrait imaginé à titre indicatif';
const String kAccrocheAffiche =
    'Si tu te reconnais, le destin a peut-être quelque chose à nous dire…';

/// Lien Google Play suivi (installations venues de l'affiche).
String lienAffiche() {
  final referrer = Uri.encodeComponent(
    'utm_source=share&utm_medium=affiche&utm_campaign=avis_de_recherche',
  );
  return 'https://play.google.com/store/apps/details?id=com.auryel.auryel'
      '&referrer=$referrer';
}

String texteDePartage() =>
    'Mon avis de recherche amoureux. Crée le tien sur Auryel : ${lienAffiche()}';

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
    Color couleur = _encre,
    double? espace,
    double? hauteur,
  }) => AuryelText.body(
    fontSize: taille,
    fontWeight: graisse,
    color: couleur,
    letterSpacing: espace,
    height: hauteur,
  );

  Widget _affiche() => Container(
    color: _papier,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Bandeau d'en-tête : émetteur et numéro de dossier.
        Container(
          color: _encre,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          child: Row(
            children: [
              Text(
                'AURYEL',
                style: _sans(
                  10,
                  graisse: FontWeight.w700,
                  couleur: Colors.white,
                  espace: 4,
                ),
              ),
              const Spacer(),
              Text(
                'DOSSIER N° ${fiche.dossier}',
                key: const Key('affiche-dossier'),
                style: _sans(
                  8.5,
                  couleur: const Color(0xFFD9D4CA),
                  espace: 1.2,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'AVIS DE\nRECHERCHE',
                  key: const Key('affiche-titre'),
                  textAlign: TextAlign.center,
                  style: _sans(
                    44,
                    graisse: FontWeight.w700,
                    espace: -0.8,
                    hauteur: 0.92,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  color: _rouge,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text(
                    'JE CHERCHE MON AMOUR IDÉAL',
                    textAlign: TextAlign.center,
                    style: _sans(
                      11,
                      graisse: FontWeight.w700,
                      couleur: Colors.white,
                      espace: 2.6,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(child: _photo()),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(width: 8, height: 8, color: _rouge),
                    const SizedBox(width: 6),
                    Text(
                      'SIGNALEMENT AMOUREUX',
                      style: _sans(10.5, graisse: FontWeight.w700, espace: 1.8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Container(height: 1.2, color: _encre)),
                  ],
                ),
                const SizedBox(height: 4),
                Column(
                  key: const Key('affiche-signalement'),
                  children: [
                    for (final (label, valeur) in fiche.lignes)
                      _ligne(label, valeur),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  kAccrocheAffiche,
                  textAlign: TextAlign.center,
                  style: AuryelText.displaySerif(
                    fontSize: 14.5,
                    weight: 600,
                    color: const Color(0xFF2B2B2B),
                    height: 1.15,
                  ).copyWith(fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
        ),
        // Pied : appel à créer le sien, mention en tout petit.
        Container(
          color: _encre,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Column(
            children: [
              Text(
                'Crée ton avis de recherche sur Auryel',
                style: _sans(10.5, couleur: Colors.white),
              ),
              const SizedBox(height: 3),
              Text(
                kMentionPortrait,
                key: const Key('affiche-mention'),
                style: _sans(
                  6.5,
                  graisse: FontWeight.w400,
                  couleur: const Color(0xFF9A958C),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _ligne(String label, String valeur) => Container(
    padding: const EdgeInsets.symmetric(vertical: 3.2),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _filetGris, width: 0.7)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        SizedBox(
          width: 104,
          child: Text(label, style: _sans(7.5, couleur: _gris, espace: 1)),
        ),
        Expanded(
          child: Text(
            valeur,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _sans(11, couleur: _encre),
          ),
        ),
      ],
    ),
  );

  Widget _photo() => Stack(
    fit: StackFit.expand,
    children: [
      Container(
        decoration: BoxDecoration(border: Border.all(color: _encre, width: 2)),
        child: photo != null
            ? Image.memory(
                photo!,
                key: const Key('affiche-photo'),
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.3),
                gaplessPlayback: true,
              )
            : _repli(),
      ),
      // Tampon rouge, légèrement de travers.
      Positioned(
        right: 10,
        bottom: 14,
        child: Transform.rotate(
          angle: -0.2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _papier.withValues(alpha: 0.82),
              border: Border.all(color: _rouge, width: 2.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${fiche.recherche}\nPAR LE CŒUR',
              key: const Key('affiche-tampon'),
              textAlign: TextAlign.center,
              style: _sans(
                10.5,
                graisse: FontWeight.w700,
                couleur: _rouge,
                espace: 1.4,
                hauteur: 1.1,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  /// Sans portrait : silhouette, « Son visage reste un mystère ».
  Widget _repli() => Container(
    key: const Key('affiche-repli'),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFE4E0D8), Color(0xFFC9C3B8)],
      ),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'SON VISAGE RESTE UN MYSTÈRE',
            style: _sans(
              9,
              graisse: FontWeight.w700,
              couleur: const Color(0xFF6E685F),
              espace: 1.6,
            ),
          ),
          const SizedBox(height: 8),
          const Icon(Icons.person, size: 150, color: Color(0xFF8F897F)),
          const SizedBox(height: 40),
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

  static Future<void> partager(Uint8List png) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: texteDePartage(),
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
