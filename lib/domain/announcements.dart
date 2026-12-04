/// İP-M2 (Mobil 2): etkinlik duyuru kanalı — katılımcı tarafı saf kuralları.
/// Web: js/modules/announcements/announcement-rules.js (+ announcement-feed.js).
/// Sunucu: functions/announcements.js (asıl denetim orada).
library;

/// Tepkiler (sıra web ile aynı).
const List<({String id, String emoji})> kAnnouncementReactions = <({String id, String emoji})>[
  (id: 'like', emoji: '👍'),
  (id: 'heart', emoji: '❤️'),
  (id: 'party', emoji: '🎉'),
  (id: 'wow', emoji: '😮'),
  (id: 'question', emoji: '❓'),
  (id: 'clap', emoji: '👏'),
  (id: 'laugh', emoji: '😂'),
  (id: 'pray', emoji: '🙏'),
];

const int kAnnouncementReadOnlyAfterMs = 90 * 24 * 3600 * 1000;

int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
String _s(Object? v) => v == null ? '' : '$v';

/// Program değişikliği satırı: tarih (YYYY-AA-GG) / saat / yer.
class AnnouncementSlot {
  const AnnouncementSlot({this.date = '', this.time = '', this.place = ''});
  factory AnnouncementSlot.fromMap(Object? raw) {
    final Map<String, dynamic> m = _map(raw);
    return AnnouncementSlot(date: _s(m['date']), time: _s(m['time']), place: _s(m['place']));
  }
  final String date;
  final String time;
  final String place;

  /// "12.11.2026 · 14:00 · A Salonu" (web formatSlot).
  String get line {
    final String d = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date) ? date.split('-').reversed.join('.') : '';
    return <String>[d, time, place].where((String x) => x.isNotEmpty).join(' · ');
  }
}

/// `events/{eventId}/announcements/{id}` (yalnız yayındakiler katılımcıya açık).
class EventAnnouncement {
  const EventAnnouncement({
    required this.id,
    this.kind = 'text',
    this.text = '',
    this.status = 'published',
    this.clubName = '',
    this.publishedAtMs = 0,
    this.editedAtMs = 0,
    this.pinned = false,
    this.reactionsOff = false,
    this.reactionCounts = const <String, int>{},
    this.imageUrl = '',
    this.imageWidth = 0,
    this.imageHeight = 0,
    this.fileUrl = '',
    this.fileName = '',
    this.fileSize = 0,
    this.address = '',
    this.mapUrl = '',
    this.before,
    this.after,
  });

  factory EventAnnouncement.fromMap(String id, Map<String, dynamic> d) {
    final Map<String, dynamic> image = _map(d['image']);
    final Map<String, dynamic> file = _map(d['file']);
    final Map<String, dynamic> loc = _map(d['location']);
    final Map<String, dynamic> sch = _map(d['schedule']);
    final Map<String, dynamic> counts = _map(d['reactionCounts']);
    return EventAnnouncement(
      id: id,
      kind: _s(d['kind']).isEmpty ? 'text' : _s(d['kind']),
      text: _s(d['text']),
      status: _s(d['status']),
      clubName: _s(d['clubName']),
      publishedAtMs: _int(d['publishedAtMs']) ?? 0,
      editedAtMs: _int(d['editedAtMs']) ?? 0,
      pinned: d['pinned'] == true,
      reactionsOff: d['reactionsOff'] == true,
      reactionCounts: <String, int>{for (final MapEntry<String, dynamic> e in counts.entries) e.key: _int(e.value) ?? 0},
      imageUrl: _s(image['url']),
      imageWidth: _int(image['width']) ?? 0,
      imageHeight: _int(image['height']) ?? 0,
      fileUrl: _s(file['url']),
      fileName: _s(file['name']),
      fileSize: _int(file['size']) ?? 0,
      address: _s(loc['address']),
      mapUrl: _s(loc['mapUrl']),
      before: sch.isEmpty ? null : AnnouncementSlot.fromMap(sch['before']),
      after: sch.isEmpty ? null : AnnouncementSlot.fromMap(sch['after']),
    );
  }

  final String id;
  final String kind;
  final String text;
  final String status;
  final String clubName;
  final int publishedAtMs;
  final int editedAtMs;
  final bool pinned;
  final bool reactionsOff;
  final Map<String, int> reactionCounts;
  final String imageUrl;
  final int imageWidth;
  final int imageHeight;
  final String fileUrl;
  final String fileName;
  final int fileSize;
  final String address;
  final String mapUrl;
  final AnnouncementSlot? before;
  final AnnouncementSlot? after;

  EventAnnouncement withCounts(Map<String, int> counts) => EventAnnouncement(
        id: id, kind: kind, text: text, status: status, clubName: clubName, publishedAtMs: publishedAtMs,
        editedAtMs: editedAtMs, pinned: pinned, reactionsOff: reactionsOff, reactionCounts: counts,
        imageUrl: imageUrl, imageWidth: imageWidth, imageHeight: imageHeight, fileUrl: fileUrl, fileName: fileName,
        fileSize: fileSize, address: address, mapUrl: mapUrl, before: before, after: after,
      );

  /// Dosya boyutu: "820 KB" / "1.4 MB".
  String get fileSizeText {
    final int kb = (fileSize / 1024).round().clamp(1, 1 << 30);
    return kb >= 1024 ? '${(kb / 1024).toStringAsFixed(1)} MB' : '$kb KB';
  }
}

/// Akış sırası: sabitlenen en üstte, sonra en yeni.
List<EventAnnouncement> sortAnnouncementFeed(Iterable<EventAnnouncement> items) {
  final List<EventAnnouncement> out = items.toList();
  out.sort((EventAnnouncement a, EventAnnouncement b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return b.publishedAtMs.compareTo(a.publishedAtMs);
  });
  return out;
}

/// Son okumadan sonra yayınlanan duyuru sayısı.
int announcementUnreadCount(Iterable<EventAnnouncement> items, int lastReadAtMs) =>
    items.where((EventAnnouncement a) => a.status == 'published' && a.publishedAtMs > lastReadAtMs).length;

/// Belgedeki taban sayı + reaction_shards parçaları; eksi görünmez.
Map<String, int> mergeReactionCounts(Map<String, Object?>? base, List<Map<String, Object?>> shards) {
  final Map<String, int> out = <String, int>{for (final ({String id, String emoji}) r in kAnnouncementReactions) r.id: 0};
  for (final Map<String, Object?> src in <Map<String, Object?>>[base ?? const <String, Object?>{}, ...shards]) {
    for (final ({String id, String emoji}) r in kAnnouncementReactions) {
      out[r.id] = out[r.id]! + (_int(src[r.id]) ?? 0);
    }
  }
  return out.map((String k, int v) => MapEntry<String, int>(k, v < 0 ? 0 : v));
}

/// Etkinlik bitişinden 3 saat + 90 gün sonrasına kadar tepki verilebilir.
bool announcementCanReact(int eventEndMs, int nowMs) =>
    eventEndMs <= 0 || nowMs < eventEndMs + 3 * 3600 * 1000 + kAnnouncementReadOnlyAfterMs;

const Set<String> _errors = <String>{
  'announcements-off', 'not-allowed', 'plan-feature', 'event-cancelled', 'read-only', 'announcement-not-found',
  'not-registered', 'too-fast', 'club-banned', 'club-not-approved',
};

/// Sunucu nedeni → çeviri anahtarı (ann.err.*).
String announcementErrorKey(String? reason) => _errors.contains(reason) ? 'ann.err.$reason' : 'ann.err.generic';

/// Metindeki http/https bağlantılarının yerleri (tıklanabilir yapmak için).
List<({int start, int end})> announcementLinks(String text) => <({int start, int end})>[
      for (final RegExpMatch m in RegExp(r'https?://[^\s<]{2,300}').allMatches(text)) (start: m.start, end: m.end),
    ];
