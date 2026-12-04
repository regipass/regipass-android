/// İP-M1 (Mobil 1): atölye seçimi — canlı izleme + sanal sıradan istek.
/// Web karşılığı: js/modules/workshops/workshop-api.js (watchWorkshops, queueWorkshopRequest).
/// Sunucu: functions/workshops.js (workshopRequest → workshop_requests/{requestId}).
library;

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'firebase_refs.dart';

/// Atölye ekranının canlı verisi.
class WorkshopData {
  const WorkshopData({this.config, this.live = const <String, Map<String, dynamic>>{}, this.mine});
  final Map<String, dynamic>? config;
  final Map<String, Map<String, dynamic>> live;
  final Map<String, dynamic>? mine;

  WorkshopData copyWith({Object? config = _keep, Map<String, Map<String, dynamic>>? live, Object? mine = _keep}) => WorkshopData(
        config: identical(config, _keep) ? this.config : config as Map<String, dynamic>?,
        live: live ?? this.live,
        mine: identical(mine, _keep) ? this.mine : mine as Map<String, dynamic>?,
      );
}

const Object _keep = Object();

/// Sunucunun "olmadı" yanıtı (ret nedeni + ayrıntı).
class WorkshopRequestError implements Exception {
  const WorkshopRequestError(this.reason, [this.details = const <String, dynamic>{}]);
  final String reason;
  final Map<String, dynamic> details;
  @override
  String toString() => 'WorkshopRequestError($reason)';
}

class WorkshopService {
  WorkshopService({this.dbOverride, this.functionsOverride});

  /// Testte sahte Firestore / Functions; boşsa uygulamanın kendi örnekleri.
  final FirebaseFirestore? dbOverride;
  final FirebaseFunctions? functionsOverride;
  FirebaseFirestore get db => dbOverride ?? fbDb;
  FirebaseFunctions get functions => functionsOverride ?? fbFunctions;

  /// app_config/features.workshops (okunamazsa kapalı).
  Future<bool> flag() async {
    try {
      final Snap snap = await db.collection('app_config').doc('features').get();
      return snap.data()?['workshops'] == true;
    } catch (_) {
      return false;
    }
  }

  /// event_workshops/{eventId} + live alt koleksiyonu + workshop_picks/{eventId}_{uid}.
  Stream<WorkshopData> watch(String eventId, String uid) {
    late StreamController<WorkshopData> ctrl;
    final List<StreamSubscription<Object?>> subs = <StreamSubscription<Object?>>[];
    WorkshopData state = const WorkshopData();
    void emit() {
      if (!ctrl.isClosed) ctrl.add(state);
    }

    ctrl = StreamController<WorkshopData>(
      onListen: () {
        subs.add(db.collection('event_workshops').doc(eventId).snapshots().listen((Snap s) {
          final Map<String, dynamic>? d = s.data();
          final bool has = s.exists && d != null && d['workshops'] is List && (d['workshops'] as List).isNotEmpty;
          state = state.copyWith(config: has ? d : null);
          emit();
        }, onError: (_) {
          state = state.copyWith(config: null);
          emit();
        }));
        subs.add(db.collection('event_workshops').doc(eventId).collection('live').snapshots().listen((QSnap q) {
          state = state.copyWith(live: <String, Map<String, dynamic>>{for (final QueryDocumentSnapshot<Map<String, dynamic>> d in q.docs) d.id: d.data()});
          emit();
        }, onError: (_) {}));
        if (uid.isNotEmpty) {
          subs.add(db.collection('workshop_picks').doc('${eventId}_$uid').snapshots().listen((Snap s) {
            state = state.copyWith(mine: s.exists ? s.data() : null);
            emit();
          }, onError: (_) {}));
        }
      },
      onCancel: () async {
        for (final StreamSubscription<Object?> s in subs) {
          await s.cancel();
        }
      },
    );
    return ctrl.stream;
  }

  static String _nonce() {
    const String abc = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final Random r = Random.secure();
    return List<String>.generate(16, (_) => abc[r.nextInt(abc.length)]).join();
  }

  /// İsteği sanal sıraya yazar ve sonucu bekler (web queueWorkshopRequest).
  /// [action]: select | wait | release | leave | claim | decline. [onQueued]: sıradayken.
  Future<Map<String, dynamic>> request(
    String eventId,
    String uid,
    String action,
    String workshopId, {
    String? swapFrom,
    bool waitIfFull = false,
    void Function()? onQueued,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final String requestId = '${eventId}_${uid}_${_nonce()}';
    final Completer<Map<String, dynamic>> done = Completer<Map<String, dynamic>>();
    void settle(Map<String, dynamic> d) {
      if (done.isCompleted) return;
      final Object? reason = d['reason'];
      if (reason is String && reason.isNotEmpty) {
        done.completeError(WorkshopRequestError(reason, d['details'] is Map ? Map<String, dynamic>.from(d['details'] as Map) : <String, dynamic>{}));
      } else {
        done.complete(<String, dynamic>{...d, 'requestId': requestId});
      }
    }

    final StreamSubscription<Snap> sub = db.collection('workshop_requests').doc(requestId).snapshots().listen((Snap s) {
      if (!s.exists) return;
      final Map<String, dynamic> d = s.data() ?? <String, dynamic>{};
      if (d['status'] == 'done') {
        settle(d);
      } else {
        onQueued?.call();
      }
    }, onError: (_) {});
    try {
      functions
          .httpsCallable('workshopRequest', options: HttpsCallableOptions(timeout: const Duration(seconds: 130)))
          .call(<String, Object?>{
            'eventId': eventId,
            'requestId': requestId,
            'action': action,
            'workshopId': workshopId,
            'swapFrom': swapFrom,
            'waitIfFull': waitIfFull,
          })
          .then((HttpsCallableResult<Object?> r) {
            final Object? data = r.data;
            if (data is Map) {
              final Map<String, dynamic> d = Map<String, dynamic>.from(data);
              if (d['status'] == 'done') {
                settle(d);
              } else {
                onQueued?.call();
              }
            }
          })
          .catchError((Object e) {
            if (done.isCompleted) return;
            if (e is FirebaseFunctionsException) {
              final Object? det = e.details;
              final Map<String, dynamic> details = det is Map ? Map<String, dynamic>.from(det) : <String, dynamic>{};
              done.completeError(WorkshopRequestError('${details['reason'] ?? e.message ?? 'generic'}', details));
            } else {
              done.completeError(const WorkshopRequestError('generic'));
            }
          });
      return await done.future.timeout(timeout, onTimeout: () => throw const WorkshopRequestError('queue-timeout'));
    } finally {
      await sub.cancel();
    }
  }
}
