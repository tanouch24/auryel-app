import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/chat_tirage.dart';
import '../data/tarot_deck.dart';
import '../theme/auryel_theme.dart';
import 'tarot_card_back.dart';

/// Rangée de cartes d'un tirage fait par le guide dans la discussion,
/// affichée AVANT le texte du message.
///
/// - Images des arcanes de l'Explorer (par clé) ; clé inconnue : carte dorée
///   avec le nom.
/// - Position sous chaque carte, carte tête en bas si renversée.
/// - [animate] : retournement une par une (première apparition seulement).
/// - Tap : la carte en grand, avec son nom.
class ChatTirageRow extends StatefulWidget {
  const ChatTirageRow({
    super.key,
    required this.tirage,
    this.animate = false,
    this.onRevealed,
  });

  final ChatTirage tirage;
  final bool animate;

  /// Appelé quand toutes les cartes sont retournées (aussitôt sans
  /// animation).
  final VoidCallback? onRevealed;

  /// Durée totale du retournement de [count] cartes.
  static Duration flipTotal(int count) => Duration(
    milliseconds:
        _ChatTirageRowState._staggerMs * (count + 1) +
        _ChatTirageRowState._flipMs,
  );

  /// Ratio largeur / hauteur des cartes (`tarot_card_back.webp`).
  static const double cardRatio = 781 / 1312;

  @override
  State<ChatTirageRow> createState() => _ChatTirageRowState();
}

class _ChatTirageRowState extends State<ChatTirageRow>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  final List<Animation<double>> _flips = [];

  static const _flipMs = 520;
  static const _staggerMs = 380;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      final done = widget.onRevealed;
      if (done != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => done());
      }
      return;
    }
    final n = widget.tirage.cards.length;
    final totalMs = _staggerMs * (n + 1) + _flipMs;
    final c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    _controller = c;
    for (var i = 0; i < n; i++) {
      final start = _staggerMs * (i + 1) / totalMs;
      final end = (_staggerMs * (i + 1) + _flipMs) / totalMs;
      _flips.add(
        CurvedAnimation(
          parent: c,
          curve: Interval(start, math.min(1.0, end), curve: Curves.easeInOut),
        ),
      );
    }
    c.forward().whenComplete(() {
      if (mounted) widget.onRevealed?.call();
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _open(ChatTirageCard card, int index) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (context) => _CardZoom(card: card, index: index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.tirage.cards;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 10.0;
        final perRow = math.min(cards.length, 3);
        final avail = box.maxWidth.isFinite ? box.maxWidth : 320.0;
        final w = math.min(92.0, (avail - gap * (perRow - 1)) / perRow);
        return Padding(
          key: const Key('chat-tirage'),
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Wrap(
            spacing: gap,
            runSpacing: 12,
            children: [
              for (var i = 0; i < cards.length; i++)
                _CardTile(
                  key: Key('chat-tirage-card-$i'),
                  card: cards[i],
                  index: i,
                  width: w,
                  flip: i < _flips.length ? _flips[i] : null,
                  onTap: () => _open(cards[i], i),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _semanticLabel(ChatTirageCard card, int index) {
  final pos = card.position == null ? '' : ', ${card.position}';
  final rev = card.reversed ? ', renversée' : '';
  return 'Carte ${index + 1}$pos : ${card.name}$rev';
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    super.key,
    required this.card,
    required this.index,
    required this.width,
    required this.onTap,
    this.flip,
  });

  final ChatTirageCard card;
  final int index;
  final double width;
  final Animation<double>? flip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final height = width / ChatTirageRow.cardRatio;
    final face = CardFace(card: card, width: width);
    final flip = this.flip;
    final visual = flip == null
        ? face
        : AnimatedBuilder(
            animation: flip,
            builder: (context, _) {
              final t = flip.value;
              final angle = t * math.pi;
              final showFace = t >= 0.5;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(showFace ? angle - math.pi : angle),
                child: showFace
                    ? face
                    : SizedBox(
                        width: width,
                        height: height,
                        child: const TarotCardBack(),
                      ),
              );
            },
          );
    return Semantics(
      button: true,
      label: _semanticLabel(card, index),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: width, height: height, child: visual),
              if (card.position != null) ...[
                const SizedBox(height: 6),
                Text(
                  card.position!,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AuryelText.body(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ],
              if (card.reversed)
                Text(
                  'renversée',
                  style: AuryelText.body(
                    fontSize: 10.5,
                    color: AuryelColors.textMuted,
                  ).copyWith(fontStyle: FontStyle.italic),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Face d'une carte : image de l'arcane (tête en bas si renversée), ou carte
/// dorée avec le nom si la clé est inconnue / l'image absente.
class CardFace extends StatelessWidget {
  const CardFace({super.key, required this.card, required this.width});

  final ChatTirageCard card;
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width / ChatTirageRow.cardRatio;
    final arcana = tarotArcanaByKey(card.key);
    final fallback = _GoldCard(name: card.name, width: width, height: height);
    Widget face = arcana == null
        ? fallback
        : Image.asset(
            arcana.assetPath,
            key: Key('chat-tirage-face-${card.key}'),
            width: width,
            height: height,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => fallback,
          );
    if (card.reversed && arcana != null) {
      face = RotatedBox(
        key: const Key('chat-tirage-reversed'),
        quarterTurns: 2,
        child: face,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(width * 0.08),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.gold.withValues(alpha: 0.28),
            blurRadius: 14,
          ),
        ],
      ),
      child: face,
    );
  }
}

class _GoldCard extends StatelessWidget {
  const _GoldCard({
    required this.name,
    required this.width,
    required this.height,
  });

  final String name;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('chat-tirage-fallback'),
      width: width,
      height: height,
      padding: EdgeInsets.all(width * 0.1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(width * 0.08),
        color: AuryelColors.backgroundDeep,
        border: Border.all(color: AuryelColors.goldLight, width: 1.5),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AuryelColors.gold.withValues(alpha: 0.22),
            AuryelColors.backgroundDeep,
          ],
        ),
      ),
      child: Text(
        name,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: AuryelText.displaySerif(
          fontSize: math.max(11, width * 0.15),
          color: AuryelColors.goldLight,
        ),
      ),
    );
  }
}

/// La carte en grand, avec son nom et sa position.
class _CardZoom extends StatelessWidget {
  const _CardZoom({required this.card, required this.index});

  final ChatTirageCard card;
  final int index;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = math.min(size.width * 0.62, 260.0);
    return Semantics(
      label: _semanticLabel(card, index),
      child: GestureDetector(
        key: const Key('chat-tirage-zoom'),
        onTap: () => Navigator.of(context).maybePop(),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CardFace(card: card, width: w),
              const SizedBox(height: 18),
              Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    Text(
                      card.name,
                      textAlign: TextAlign.center,
                      style: AuryelText.displaySerif(
                        fontSize: 26,
                        color: AuryelColors.goldLight,
                      ),
                    ),
                    if (card.position != null || card.reversed)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          [
                            ?card.position,
                            if (card.reversed) 'renversée',
                          ].join(', '),
                          style: AuryelText.body(
                            fontSize: 14,
                            color: AuryelColors.textSecondary,
                          ),
                        ),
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
