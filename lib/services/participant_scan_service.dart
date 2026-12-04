/// İP-M1 (Mobil 1): katılımcının uygulama içinden okuttuğu stant / salon QR'ı.
/// Web karşılığı: js/pages/passport-page.js (stampPassport), js/pages/hall-page.js (hallCheckIn).
/// İmza, süre ve kurallar sunucuda (functions/passport.js, functions/halls.js).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../domain/regipass_qr.dart';
import 'firebase_refs.dart';

/// Sunucu sonucu ya da ret nedeni.
class ScanCallResult {
  const ScanCallResult({this.data = const <String, dynamic>{}, this.reason, this.details = const <String, dynamic>{}, this.offline = false});
  final Map<String, dynamic> data;
  final String? reason;
  final Map<String, dynamic> details;
  final bool offline;
  bool get ok => reason == null && !offline;
  String? get result => data['result'] is String ? data['result'] as String : null;
}

class ParticipantScanService {
  ParticipantScanService({this.functionsOverride, this.dbOverride});
  final FirebaseFunctions? functionsOverride;
  final FirebaseFirestore? dbOverride;
  FirebaseFunctions get _fn => functionsOverride ?? fbFunctions;
  FirebaseFirestore get _db => dbOverride ?? fbDb;

  Future<ScanCallResult> _call(String name, Map<String, Object?> data) async {
    try {
      final HttpsCallableResult<Object?> r = await _fn
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
          .call(data);
      final Object? raw = r.data;
      return ScanCallResult(data: raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});
    } on FirebaseFunctionsException catch (e) {
      final Object? det = e.details;
      final Map<String, dynamic> details = det is Map ? Map<String, dynamic>.from(det) : <String, dynamic>{};
      if (e.code == 'unavailable' || e.code == 'deadline-exceeded') return const ScanCallResult(offline: true);
      return ScanCallResult(reason: '${details['reason'] ?? e.message ?? 'generic'}', details: details);
    } catch (_) {
      return const ScanCallResult(offline: true);
    }
  }

  /// Stant mührü (dönen kod ya da sabit QR).
  Future<ScanCallResult> stamp(RegipassQr qr) => _call('stampPassport', <String, Object?>{
        'eventId': qr.eventId,
        'stopId': qr.stopId,
        if (qr.isStaticStop) ...<String, Object?>{'static': true, 'v': qr.staticV} else 'slot': qr.slot,
        'sig': qr.sig,
      });

  /// Salon girişi.
  Future<ScanCallResult> hallCheckIn(RegipassQr qr) => _call('hallCheckIn', <String, Object?>{
        'eventId': qr.eventId,
        'hallId': qr.hallId,
        'slot': qr.slot,
        'sig': qr.sig,
      });

  /// Organizatör kısa adı (`/o/<ad>`) → clubId (club_directory; yoksa boş).
  Future<String> clubIdForHandle(String handle) async {
    try {
      final QSnap q = await _db.collection('club_directory').where('handle', isEqualTo: handle).limit(1).get();
      return q.docs.isEmpty ? '' : q.docs.first.id;
    } catch (_) {
      return '';
    }
  }
}
