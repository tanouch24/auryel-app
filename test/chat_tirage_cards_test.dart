import 'package:auryel/data/chat_tirage.dart';
import 'package:auryel/data/consultation.dart';
import 'package:auryel/widgets/chat_tirage_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Vrai tirage de cartes dans la discussion (20/10/2026).
Map<String, dynamic> _tirageJson({String key2 = 'le_chariot'}) => {
  'spread': 'trois_cartes',
  'cards': [
    {
      'key': 'l_amoureux',
      'name': 'L’Amoureux',
      'position': 'Toi',
      'reversed': false,
    },
    {'key': key2, 'name': 'Le Chariot', 'position': 'Lui', 'reversed': true},
    {'key': 'le_soleil', 'name': 'Le Soleil', 'position': 'Votre lien'},
  ],
};

Future<void> _pump(WidgetTester t, ChatTirage tirage, {bool animate = false}) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 800);
  addTearDown(t.view.reset);
  return t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: ChatTirageRow(tirage: tirage, animate: animate),
        ),
      ),
    ),
  );
}

void main() {
  group('lecture du champ tirage', () {
    test('réponse du chat (racine ou message) et historique', () {
      final root = ConsultationMessageResponse.fromJson({
        'reply': 'Je vois L’Amoureux…',
        'tirage': _tirageJson(),
      });
      expect(root.tirage!.cards, hasLength(3));
      expect(root.tirage!.cards[1].reversed, isTrue);
      expect(root.tirage!.cards[2].reversed, isFalse);
      final nested = ConsultationMessageResponse.fromJson({
        'reply': 'x',
        'message': {'tirage': _tirageJson()},
      });
      expect(nested.tirage!.spread, 'trois_cartes');
      final history = ConsultationMessageDto.fromJson({
        'role': 'assistant',
        'content': 'x',
        'tirage': _tirageJson(),
      });
      expect(history.tirage!.cards.first.position, 'Toi');
    });

    test('sans tirage ou mal formé : rien', () {
      expect(ConsultationMessageResponse.fromJson({'reply': 'x'}).tirage, null);
      expect(ChatTirage.tryFromJson('cartes'), isNull);
      expect(ChatTirage.tryFromJson({'cards': []}), isNull);
      expect(
        ChatTirage.tryFromJson({
          'cards': [
            {'name': 'Sans clé'},
            42,
          ],
        }),
        isNull,
      );
    });
  });

  testWidgets('3 cartes tiennent sur 360 px, positions et libellés', (t) async {
    await _pump(t, ChatTirage.tryFromJson(_tirageJson())!);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    for (var i = 0; i < 3; i++) {
      final r = t.getRect(find.byKey(Key('chat-tirage-card-$i')));
      expect(r.right, lessThanOrEqualTo(360 - 18));
      expect(r.top, t.getRect(find.byKey(const Key('chat-tirage-card-0'))).top);
    }
    expect(find.text('Toi'), findsOneWidget);
    expect(find.text('Votre lien'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Carte 2, Lui : Le Chariot, renversée'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('chat-tirage-face-l_amoureux')),
      findsOneWidget,
    );
  });

  testWidgets('renversée : carte tête en bas', (t) async {
    await _pump(t, ChatTirage.tryFromJson(_tirageJson())!);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-tirage-reversed')), findsOneWidget);
    expect(find.text('renversée'), findsOneWidget);
  });

  testWidgets('clé inconnue : carte dorée avec le nom', (t) async {
    await _pump(t, ChatTirage.tryFromJson(_tirageJson(key2: 'xx_inconnue'))!);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-tirage-fallback')), findsOneWidget);
    expect(find.text('Le Chariot'), findsOneWidget);
  });

  testWidgets('première apparition : retournement une par une', (t) async {
    await _pump(t, ChatTirage.tryFromJson(_tirageJson())!, animate: true);
    await t.pump();
    // Au début, les dos ; aucune face.
    expect(find.byKey(const Key('chat-tirage-face-l_amoureux')), findsNothing);
    await t.pump(const Duration(milliseconds: 700));
    expect(
      find.byKey(const Key('chat-tirage-face-l_amoureux')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('chat-tirage-face-le_soleil')), findsNothing);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-tirage-face-le_soleil')), findsOneWidget);
  });

  testWidgets('tap : la carte en grand avec son nom', (t) async {
    await _pump(t, ChatTirage.tryFromJson(_tirageJson())!);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('chat-tirage-card-0')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-tirage-zoom')), findsOneWidget);
    expect(find.text('L’Amoureux'), findsOneWidget);
    await t.tap(find.byKey(const Key('chat-tirage-zoom')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('chat-tirage-zoom')), findsNothing);
  });

  group('tirage_text_suffix', () {
    const suffix = 'Tes cartes : L’Amoureux, Le Chariot, Le Soleil.';
    test('retiré quand les cartes sont dessinées (POST et historique)', () {
      final res = ConsultationMessageResponse.fromJson({
        'reply': 'Je vois un lien fort.\n\n$suffix',
        'tirage': _tirageJson(),
        'tirage_text_suffix': suffix,
      });
      expect(res.tirage!.displayText(res.reply), 'Je vois un lien fort.');
      final h = ConsultationMessageDto.fromJson({
        'role': 'assistant',
        'content': 'Je vois un lien fort. $suffix',
        'tirage': _tirageJson(),
        'tirage_text_suffix': suffix,
      });
      expect(h.tirage!.displayText(h.content), 'Je vois un lien fort.');
    });

    test('suffixe absent du texte ou pas en fin : texte intact', () {
      final t = ChatTirage.fromMessageJson({
        'tirage': _tirageJson(),
        'tirage_text_suffix': suffix,
      })!;
      expect(t.displayText('Autre texte.'), 'Autre texte.');
      expect(t.displayText('$suffix Et puis.'), '$suffix Et puis.');
      final none = ChatTirage.fromMessageJson({'tirage': _tirageJson()})!;
      expect(none.displayText('Texte. $suffix'), 'Texte. $suffix');
    });
  });
}
