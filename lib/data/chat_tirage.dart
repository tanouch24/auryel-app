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
  const ChatTirage({
    required this.spread,
    required this.cards,
    this.textSuffix,
  });

  final String spread;
  final List<ChatTirageCard> cards;

  /// `tirage_text_suffix` : « Tes cartes : … » ajouté en fin de message pour
  /// les anciennes applis. Retiré ici puisque les cartes sont dessinées.
  final String? textSuffix;

  /// Lit `tirage` et `tirage_text_suffix` d'un même objet (racine du POST,
  /// `message` ou message d'historique).
  static ChatTirage? fromMessageJson(Map<dynamic, dynamic> json) {
    final t = tryFromJson(json['tirage']);
    if (t == null) return null;
    final suffix = json['tirage_text_suffix']?.toString();
    return ChatTirage(
      spread: t.spread,
      cards: t.cards,
      textSuffix: (suffix == null || suffix.trim().isEmpty) ? null : suffix,
    );
  }

  /// Texte affiché à côté des cartes : sans le suffixe de secours (retiré
  /// seulement s'il termine exactement le message).
  String displayText(String text) {
    final suffix = textSuffix?.trim();
    if (suffix == null || suffix.isEmpty) return text;
    final body = text.trimRight();
    if (!body.endsWith(suffix)) return text;
    return body.substring(0, body.length - suffix.length).trimRight();
  }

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
