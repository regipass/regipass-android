/// İP-M2 (Mobil 2): etkinlik duyuru kanalı — katılımcı çağrıları ve dinleme.
/// Web: js/modules/announcements/announcement-api.js. Sunucu: functions/announcements.js.
/// Anahtar (app_config/features.announcements) okunamazsa KAPALI sayılır.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/announcements.dart';
import 'firebase_refs.dart';

class AnnouncementCallError implements Exception {
  const AnnouncementCallError(this.reason);
  final String reason;
  @override
  String toString() => 'AnnouncementCallError($reason)';
}

class EventAnnouncementService {
  EventAnnouncementService({this.dbOverride, this.functionsOverride});
  final FirebaseFirestore? dbOverride;
  final FirebaseFunctions? functionsOverride;
  FirebaseFirestore get db => dbOverride ?? fbDb;
  FirebaseFunctions get functions => functionsOverride ?? fbFunctions;

  Future<Map<String, dynamic>> _features() async {
    try {
      final Snap s = await db.collection('app_config').doc('features').get();
      return s.data() ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// announcements + reactionShards anahtarları.
  Future<({bool on, bool sharded})> flags() async {
    final Map<String, dynamic> f = await _features();
    return (on: f['announcements'] == true, sharded: f['reactionShards'] == true);
  }

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data) async {
    try {
      final HttpsCallableResult<dynamic> r =
          await functions.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 30))).call(data);
      final Object? d = r.data;
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      final Object? details = e.details;
      final String reason = details is Map && details['reason'] is String ? details['reason'] as String : e.code;
      throw AnnouncementCallError(reason);
    }
  }

  CollectionReference<Map<String, dynamic>> _col(String eventId) => db.collection('events').doc(eventId).collection('announcements');

  /// Yayındaki duyurular (kurallar yalnız kayıtlıya açar).
  Stream<List<EventAnnouncement>> watchPublished(String eventId) => _col(eventId)
      .where('status', isEqualTo: 'published')
      .snapshots()
      .map((QuerySnapshot<Map<String, dynamic>> s) => <EventAnnouncement>[
            for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs) EventAnnouncement.fromMap(d.id, d.data()),
          ]);

  Future<String?> myReaction(String eventId, String annId, String uid) async {
    try {
      final Snap s = await _col(eventId).doc(annId).collection('reactions').doc(uid).get();
      final Object? r = s.data()?['r'];
      return r is String ? r : null;
    } catch (_) {
      return null;
    }
  }

  Future<int> myLastRead(String eventId, String uid) async {
    try {
      final Snap s = await db.collection('events').doc(eventId).collection('announcement_reads').doc(uid).get();
      return (s.data()?['lastReadAtMs'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<List<Map<String, Object?>>> shards(String eventId, String annId) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> s = await _col(eventId).doc(annId).collection('reaction_shards').get();
      return <Map<String, Object?>>[for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs) d.data()];
    } catch (_) {
      return const <Map<String, Object?>>[];
    }
  }

  /// Tepki ver / değiştir / geri al (null). Dönen: (benim tepkim, yeni sayılar).
  Future<({String? reaction, Map<String, int>? counts})> react(String eventId, String annId, String? reaction) async {
    final Map<String, dynamic> r = await _call('announcementReact', <String, Object?>{'eventId': eventId, 'id': annId, 'reaction': reaction});
    final Object? c = r['reactionCounts'];
    return (
      reaction: r['reaction'] is String ? r['reaction'] as String : null,
      counts: c is Map ? <String, int>{for (final MapEntry<Object?, Object?> e in c.entries) '${e.key}': (e.value as num?)?.toInt() ?? 0} : null,
    );
  }

  Future<void> markRead(String eventId) => _call('announcementMarkRead', <String, Object?>{'eventId': eventId});

  /// Randevularım rozetleri: { eventId: okunmamış }.
  Future<Map<String, int>> myBadges() async {
    if (!(await flags()).on) return const <String, int>{};
    try {
      final Map<String, dynamic> r = await _call('myAnnouncementBadges', const <String, Object?>{});
      final Object? b = r['badges'];
      if (b is! Map) return const <String, int>{};
      return <String, int>{
        for (final MapEntry<Object?, Object?> e in b.entries)
          if (e.value is Map) '${e.key}': ((e.value as Map)['unread'] as num?)?.toInt() ?? 0,
      };
    } catch (_) {
      return const <String, int>{};
    }
  }
}
