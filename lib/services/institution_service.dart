/// İP-SKS-M: kurum (SKS) paneli çağrıları — js/modules/institutions/institution-api.js,
/// kr2b-api.js karşılığı. Yetki ve aşama denetimi sunucudadır.
library;

import 'package:cloud_functions/cloud_functions.dart';

import '../domain/institution_panel.dart';
import 'firebase_refs.dart';

/// Sunucu ret nedeni (details.reason ya da mesaj).
class InstError implements Exception {
  const InstError(this.reason);
  final String reason;
  @override
  String toString() => 'InstError($reason)';
}

class InstitutionService {
  const InstitutionService({this.functionsOverride});
  final FirebaseFunctions? functionsOverride;

  FirebaseFunctions get _fn => functionsOverride ?? fbFunctions;

  Future<Object?> _call(String name, Map<String, Object?> data, {int seconds = 30}) async {
    try {
      final HttpsCallableResult<Object?> r = await _fn
          .httpsCallable(name, options: HttpsCallableOptions(timeout: Duration(seconds: seconds)))
          .call(data);
      return r.data;
    } on FirebaseFunctionsException catch (e) {
      final Object? det = e.details;
      final String reason = det is Map && det['reason'] is String
          ? det['reason'] as String
          : (RegExp(r'^[a-z-]{3,40}$').hasMatch(e.message ?? '') ? e.message! : e.code);
      throw InstError(reason);
    }
  }

  Future<List<InstOption>> myInstitutions() async => parseInstitutions(await _call('myInstitutions', <String, Object?>{}, seconds: 20));

  Future<InstOverview> overview(String id) async =>
      InstOverview.fromMap(await _call('institutionOverview', <String, Object?>{'id': id}, seconds: 120));

  Future<void> reviewEvent(String id, String eventId, {required bool approve, String reason = ''}) =>
      _call('institutionReviewEvent', <String, Object?>{'id': id, 'eventId': eventId, 'decision': approve ? 'approve' : 'reject', 'reason': reason.trim()});

  Future<ClubApplications> clubApplications(String id) async =>
      ClubApplications.fromMap(await _call('instListClubApplications', <String, Object?>{'id': id}));

  Future<void> reviewClub(String id, String clubId, {required bool approve, String reason = '', String termsVersion = ''}) => _call(
        'instReviewClub',
        <String, Object?>{
          'id': id,
          'clubId': clubId,
          'decision': approve ? 'approve' : 'reject',
          'reason': reason.trim(),
          if (approve) 'accepted': true,
          if (approve) 'termsVersion': termsVersion,
        },
      );
}
