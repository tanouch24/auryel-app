import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'web_platform.dart';

/// Web : ajoute à `MediaQuery` les marges de l'écran (encoche, barre de
/// geste) que Flutter web laisse à zéro, pour que les `SafeArea` de l'app
/// marchent aussi depuis l'icône d'écran d'accueil de l'iPhone.
/// [readInsets] : haut, droite, bas, gauche (injectable pour les tests).
class WebSafeArea extends StatelessWidget {
  const WebSafeArea({
    super.key,
    required this.child,
    this.readInsets = webSafeAreaInsets,
  });

  final Widget child;
  final List<double> Function() readInsets;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final i = readInsets();
    if (i.length != 4 || i.every((v) => v <= 0)) return child;
    final view = EdgeInsets.fromLTRB(
      math.max(mq.viewPadding.left, i[3]),
      math.max(mq.viewPadding.top, i[0]),
      math.max(mq.viewPadding.right, i[1]),
      math.max(mq.viewPadding.bottom, i[2]),
    );
    // Comme sur mobile : clavier ouvert, il couvre déjà la marge du bas.
    final padding = EdgeInsets.fromLTRB(
      view.left,
      view.top,
      view.right,
      math.max(0, view.bottom - mq.viewInsets.bottom),
    );
    return MediaQuery(
      data: mq.copyWith(viewPadding: view, padding: padding),
      child: child,
    );
  }
}
