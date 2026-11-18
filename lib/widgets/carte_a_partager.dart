// Carte à partager (11/11/2026, plan 90 jours étape 7, maquette écran 7) :
// en fin de tirage, « Ta carte du jour » : la carte réellement tirée, son nom,
// une phrase GÉNÉRIQUE de la carte (jamais la lecture personnelle : ni prénom
// ni détail intime), « Le message de <guide> pour toi », format story 9:16.
// Bouton « Partager ma carte » (WhatsApp, Instagram…). Jamais en détresse.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_mode.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import 'explorer_share.dart';
import 'gold_button.dart';

/// Contenu de la carte : nom, image et phrase générique de l'arcane.
class CarteDuJour {
  const CarteDuJour({
    required this.nom,
    required this.image,
    required this.message,
    required this.guide,
  });

  final String nom;
  final String image;
  final String message;
  final String guide;

  /// À partir de la clé de la carte tirée ; `null` si la carte est inconnue.
  static CarteDuJour? depuis(String cle, {required String guide}) {
    final a = tarotArcanaByKey(cle);
    if (a == null) return null;
    final phrase = ExplorerShareContent.shorten(a.interpretation);
    if (phrase.isEmpty) return null;
    return CarteDuJour(
      nom: a.name,
      image: a.assetPath,
      message: phrase,
      guide: guide,
    );
  }
}

/// Image verticale 9:16 (export 1080×1920), dessinée pour 360×640.
class CarteDuJourPoster extends StatelessWidget {
  const CarteDuJourPoster({super.key, required this.carte, this.boundaryKey});

  final CarteDuJour carte;
  final GlobalKey? boundaryKey;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: boundaryKey,
    child: AspectRatio(
      aspectRatio: 1080 / 1920,
      child: FittedBox(
        child: SizedBox(width: 360, height: 640, child: _poster()),
      ),
    ),
  );

  Widget _poster() => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF231A38), AuryelColors.backgroundDeep],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
      child: Column(
        children: [
          Text(
            'TA CARTE DU JOUR',
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(letterSpacing: 3),
          ),
          const SizedBox(height: 22),
          Flexible(
            child: Container(
              constraints: const BoxConstraints(maxHeight: 330),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AuryelColors.gold, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AuryelColors.gold.withValues(alpha: 0.25),
                    blurRadius: 28,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.asset(
                  carte.image,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox(width: 150),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            carte.nom,
            style: AuryelText.overline(color: AuryelColors.goldLight)
                .copyWith(letterSpacing: 2.4),
          ),
          const SizedBox(height: 12),
          Text(
            '« ${carte.message} »',
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AuryelText.quote(
              fontSize: 22,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            coachText('Le message de ${carte.guide} pour toi'),
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.goldLight,
            ),
          ),
          const Spacer(),
          Text(
            'AURYEL',
            style: AuryelText.displaySerif(
              fontSize: 16,
              weight: 600,
              letterSpacing: 6,
              color: AuryelColors.goldLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Lecture symbolique · sur $storeName',
            style: AuryelText.body(
              fontSize: 10.5,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ),
    ),
  );
}

typedef PartageCarte = Future<void> Function({
  required Uint8List image,
  required String text,
});

Future<void> _partager({required Uint8List image, required String text}) =>
    SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [
          XFile.fromData(image, mimeType: 'image/png', name: 'auryel.png'),
        ],
      ),
    );

/// Feuille « Ta carte du jour » : aperçu puis « Partager ma carte ».
Future<void> ouvrirCarteAPartager(
  BuildContext context, {
  required CarteDuJour carte,
  PartageCarte? partage,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AuryelColors.backgroundDeep,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (_) => SafeArea(
    top: false,
    child: _FeuilleCarte(carte: carte, partage: partage ?? _partager),
  ),
);

class _FeuilleCarte extends StatefulWidget {
  const _FeuilleCarte({required this.carte, required this.partage});

  final CarteDuJour carte;
  final PartageCarte partage;

  @override
  State<_FeuilleCarte> createState() => _FeuilleCarteState();
}

class _FeuilleCarteState extends State<_FeuilleCarte> {
  final _cle = GlobalKey();
  bool _occupe = false;

  Future<void> _go() async {
    if (_occupe) return;
    setState(() => _occupe = true);
    final png = await ExplorerSharePoster.capturePng(_cle);
    if (!mounted) return;
    if (png == null) {
      setState(() => _occupe = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('L’image n’a pas pu être préparée.')),
      );
      return;
    }
    try {
      await widget.partage(
        image: png,
        text:
            'Ma carte du jour sur Auryel $kHashtagAuryel '
            '${explorerShareStoreLink('tarot')}',
      );
    } catch (_) {
      // Partage annulé : rien à signaler.
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AuryelColors.glassBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: (h * 0.6).clamp(300.0, 560.0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CarteDuJourPoster(
                key: const Key('carte-du-jour-poster'),
                carte: widget.carte,
                boundaryKey: _cle,
              ),
            ),
          ),
          const SizedBox(height: 16),
          AuryelGoldButton(
            key: const Key('carte-partager'),
            label: _occupe ? 'Un instant…' : 'Partager ma carte',
            enabled: !_occupe,
            onTap: _go,
          ),
          const SizedBox(height: 6),
          Text(
            'Ni ton prénom ni ta question ne figurent sur l’image.',
            textAlign: TextAlign.center,
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
          ),
        ],
      ),
    );
  }
}
