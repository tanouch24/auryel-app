/// Tirage de cartes joint à un message du guide (`"tirage"` dans la réponse
/// du chat et dans l'historique). Le texte du message nomme déjà les cartes :
/// ceci n'est que leur présentation visuelle.
class ChatTirageCard {
  const ChatTirageCard({
    required this.key,
    required this.name,
    this.position,
    this.reversed = false,
  });

  /// Clé d'arcane (celles de l'Explorer tarot), peut être inconnue.
  final String key;
  final String name;
  final String? position;
  final bool reversed;
}

class ChatTirage {
  const ChatTirage({required this.spread, required this.cards});

  final String spread;
  final List<ChatTirageCard> cards;

  /// Au plus 10 cartes affichées (au-delà : ignorées).
  static const int maxCards = 10;

  /// Lecture tolérante : `null` si absent, mal formé ou sans carte valable.
  static ChatTirage? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final list = raw['cards'];
    if (list is! List) return null;
    String? s(Object? v) {
      final t = v?.toString().trim();
      return (t == null || t.isEmpty) ? null : t;
    }

    final cards = <ChatTirageCard>[];
    for (final c in list) {
      if (c is! Map) continue;
      final key = s(c['key']);
      final name = s(c['name']) ?? key;
      if (key == null || name == null) continue;
      cards.add(
        ChatTirageCard(
          key: key.toLowerCase(),
          name: name,
          position: s(c['position']),
          reversed: c['reversed'] == true,
        ),
      );
      if (cards.length >= maxCards) break;
    }
    if (cards.isEmpty) return null;
    return ChatTirage(spread: s(raw['spread']) ?? '', cards: cards);
  }
}
