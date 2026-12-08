/// İP-SOH-2 (mobil): etkinlik sohbet grubu — mesaj modeli.
/// Sunucu: functions/eventChat.js. Web: js/pages/event-chat.js.
/// Mobilde sohbet yalnız okunur; organizatör web'den yazar.
library;

class ChatMedia {
  const ChatMedia({required this.url, required this.kind, this.w = 0, this.h = 0});
  final String url;
  final String kind; // image | video
  final int w;
  final int h;
  bool get isVideo => kind == 'video';

  static ChatMedia? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? url = raw['url'];
    if (url is! String || !url.startsWith('https://')) return null;
    return ChatMedia(
      url: url,
      kind: raw['kind'] == 'video' ? 'video' : 'image',
      w: (raw['w'] as num?)?.toInt() ?? 0,
      h: (raw['h'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.text,
    required this.createdAtMs,
    this.byName = '',
    this.media = const <ChatMedia>[],
    this.editedAtMs = 0,
    this.deleted = false,
    this.deletedByAdmin = false,
  });

  final String id;
  final String text;
  final int createdAtMs;
  final String byName;
  final List<ChatMedia> media;
  final int editedAtMs;
  final bool deleted;
  final bool deletedByAdmin;
  bool get edited => editedAtMs > 0;

  factory ChatMessage.fromMap(String id, Map<String, dynamic> d) {
    final bool deleted = d['deleted'] == true;
    return ChatMessage(
      id: id,
      text: deleted ? '' : (d['text'] is String ? d['text'] as String : ''),
      createdAtMs: (d['createdAtMs'] as num?)?.toInt() ?? 0,
      byName: d['byName'] is String ? d['byName'] as String : '',
      media: deleted
          ? const <ChatMedia>[]
          : <ChatMedia>[
              for (final Object? m in (d['media'] is List ? d['media'] as List<Object?> : const <Object?>[]))
                if (ChatMedia.fromMap(m) case final ChatMedia x) x,
            ],
      editedAtMs: (d['editedAtMs'] as num?)?.toInt() ?? 0,
      deleted: deleted,
      deletedByAdmin: deleted && d['deletedBy'] == 'admin',
    );
  }
}

/// Metni düz yazı ve bağlantı parçalarına böler (web linkify ile aynı kural).
List<({String text, bool link})> splitLinks(String text) {
  final RegExp re = RegExp(r'https?://[^\s<]+[^\s<.,;:!?)\]]');
  final List<({String text, bool link})> out = <({String text, bool link})>[];
  int at = 0;
  for (final RegExpMatch m in re.allMatches(text)) {
    if (m.start > at) out.add((text: text.substring(at, m.start), link: false));
    out.add((text: m.group(0)!, link: true));
    at = m.end;
  }
  if (at < text.length) out.add((text: text.substring(at), link: false));
  return out;
}
