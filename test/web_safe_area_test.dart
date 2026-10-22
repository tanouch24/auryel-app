import 'package:auryel/web/web_safe_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<MediaQueryData> pump(
    WidgetTester tester,
    List<double> insets, {
    double keyboard = 0,
  }) async {
    late MediaQueryData seen;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(440, 956),
          viewInsets: EdgeInsets.only(bottom: keyboard),
        ),
        child: WebSafeArea(
          readInsets: () => insets,
          child: Builder(
            builder: (c) {
              seen = MediaQuery.of(c);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return seen;
  }

  testWidgets('marges de l\'iPhone transmises aux SafeArea', (tester) async {
    final mq = await pump(tester, [62, 0, 34, 0]);
    expect(mq.padding, const EdgeInsets.only(top: 62, bottom: 34));
    expect(mq.viewPadding, const EdgeInsets.only(top: 62, bottom: 34));
  });

  testWidgets('clavier ouvert : plus de marge en bas', (tester) async {
    final mq = await pump(tester, [62, 0, 34, 0], keyboard: 300);
    expect(mq.padding.bottom, 0);
    expect(mq.padding.top, 62);
  });

  testWidgets('Safari classique (marges nulles) : inchangé', (tester) async {
    final mq = await pump(tester, [0, 0, 0, 0]);
    expect(mq.padding, EdgeInsets.zero);
  });
}
