/// İP-GR (mobil 1.0.13): görevli olduğum etkinlikler (myStaffEvents).
library;

import 'package:cloud_functions/cloud_functions.dart';

import 'firebase_refs.dart';

class StaffEvent {
  const StaffEvent({
    required this.eventId,
    required this.clubId,
    required this.title,
    this.clubName = '',
    this.role = 'gate',
    this.eventDateAtMs = 0,
    this.eventStartTime = '',
    this.online = false,
    this.locationName = '',
    this.passport = false,
    this.halls = false,
    this.workshops = false,
    this.vouchers = false,
    this.managed = false,
    this.stops = const <String>[],
    this.workshopIds = const <String>[],
  });

  factory StaffEvent.fromMap(Map<String, dynamic> m) => StaffEvent(
        eventId: '${m['eventId'] ?? ''}',
        clubId: '${m['clubId'] ?? ''}',
        title: '${m['title'] ?? ''}',
        clubName: '${m['clubName'] ?? ''}',
        role: '${m['role'] ?? 'gate'}',
        eventDateAtMs: (m['eventDateAtMs'] as num?)?.toInt() ?? 0,
        eventStartTime: '${m['eventStartTime'] ?? ''}',
        online: m['eventFormat'] == 'online',
        locationName: '${m['locationName'] ?? ''}',
        // İP-M1: görevli ekranındaki okutma düğmeleri için (sunucu myStaffEvents).
        passport: m['passport'] == true,
        halls: m['halls'] == true,
        workshops: m['workshops'] == true,
        vouchers: m['vouchers'] == true,
        managed: m['managed'] == true,
        stops: m['stops'] is List ? <String>[for (final Object? x in m['stops'] as List) '$x'] : const <String>[],
        workshopIds: m['workshopIds'] is List ? <String>[for (final Object? x in m['workshopIds'] as List) '$x'] : const <String>[],
      );

  final String eventId;
  final String clubId;
  final String title;
  final String clubName;
  final String role;
  final int eventDateAtMs;
  final String eventStartTime;
  final bool online;
  final String locationName;
  final bool passport;
  final bool halls;
  final bool workshops;
  final bool vouchers;
  final bool managed;

  /// Stant görevlisinin kapsamı (boş → tüm duraklar).
  final List<String> stops;

  /// Eğitmenin kapsamı (boş → tüm atölyeler).
  final List<String> workshopIds;
}

class StaffService {
  const StaffService({this.functions});

  final FirebaseFunctions? functions;

  Future<List<StaffEvent>> myStaffEvents() async {
    final HttpsCallableResult<Object?> result = await (functions ?? fbFunctions)
        .httpsCallable('myStaffEvents', options: HttpsCallableOptions(timeout: const Duration(seconds: 30)))
        .call(<String, Object?>{});
    final Object? raw = result.data;
    final Object? list = raw is Map ? raw['events'] : null;
    if (list is! List) return const <StaffEvent>[];
    return <StaffEvent>[
      for (final Object? e in list)
        if (e is Map) StaffEvent.fromMap(Map<String, dynamic>.from(e)),
    ];
  }
}
