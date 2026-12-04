/// İP-M2 (Mobil 2): profil durumu / okul e-postası / doğum yılı anahtarları ve çağrıları.
/// Web: js/modules/profile/profile-feature.js, edu-api.js, birthyear-prompt.js,
///      js/modules/auth/age-declaration.js. Sunucu: functions/eduVerify.js, ageDeclaration.js.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/profile_status.dart';
import 'firebase_refs.dart';

/// app_config/features anahtarları (okunamazsa hepsi KAPALI).
class ProfileFeatureFlags {
  const ProfileFeatureFlags({this.profileStatus = false, this.eduVerify = false, this.demographics = false});
  final bool profileStatus;

  /// Okul e-postası doğrulaması (profileStatus da açık olmalı).
  final bool eduVerify;

  /// Doğum yılı zorunlu (İP-SP1).
  final bool demographics;
}

final FutureProvider<ProfileFeatureFlags> profileFeatureFlagsProvider = FutureProvider<ProfileFeatureFlags>((Ref ref) async {
  try {
    final Snap s = await fbDb.collection('app_config').doc('features').get();
    final Map<String, dynamic> f = s.data() ?? <String, dynamic>{};
    final bool ps = f['profileStatus'] == true;
    return ProfileFeatureFlags(profileStatus: ps, eduVerify: ps && f['eduVerify'] == true, demographics: f['demographics'] == true);
  } catch (_) {
    return const ProfileFeatureFlags();
  }
});

class EduCallError implements Exception {
  const EduCallError(this.reason, this.code, [this.details = const <String, Object?>{}]);
  final String reason;
  final String code;
  final Map<String, Object?> details;
  @override
  String toString() => 'EduCallError($reason)';
}

class ProfileFeaturesService {
  ProfileFeaturesService({this.dbOverride, this.functionsOverride});
  final FirebaseFirestore? dbOverride;
  final FirebaseFunctions? functionsOverride;
  FirebaseFirestore get db => dbOverride ?? fbDb;
  FirebaseFunctions get functions => functionsOverride ?? fbFunctions;

  Future<Map<String, dynamic>> _call(String name, Map<String, Object?> data, {int seconds = 30}) async {
    try {
      final HttpsCallableResult<dynamic> r =
          await functions.httpsCallable(name, options: HttpsCallableOptions(timeout: Duration(seconds: seconds))).call(data);
      final Object? d = r.data;
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      final Map<String, Object?> details = e.details is Map ? Map<String, Object?>.from(e.details as Map) : <String, Object?>{};
      throw EduCallError('${details['reason'] ?? ''}', e.code, details);
    }
  }

  // ── Okul e-postası ──
  /// { status: "sent" | "already-verified", masked?, university?, untilMs? }
  Future<Map<String, dynamic>> sendEduCode(String email, {String university = '', String status = ''}) =>
      _call('eduSendCode', <String, Object?>{'email': email.trim(), 'university': university, 'status': status});

  /// { status: "verified", untilMs, university, domain }
  Future<Map<String, dynamic>> verifyEduCode(String code) => _call('eduVerifyCode', <String, Object?>{'code': code});

  // ── 18+ beyanı (sunucu yazar; olmazsa bir sonraki açılışta yeniden denenir) ──
  static const String _pendingKey = 'regipass_pending_age_decl_v1';

  Future<bool> declareAgeOver18(String uid, String source) async {
    try {
      await _call('declareAgeOver18', ageDeclRequest(source), seconds: 20);
      await _clearPending();
      return true;
    } catch (_) {
      try {
        final SharedPreferences p = await SharedPreferences.getInstance();
        await p.setString(_pendingKey, '$uid|$source');
      } catch (_) {
        // depolama yok
      }
      return false;
    }
  }

  Future<void> _clearPending() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.remove(_pendingKey);
    } catch (_) {}
  }

  /// Önceki ekranda yazılamayan beyanı yeniden dener (aynı hesap için).
  Future<bool> retryPendingAgeDeclaration(String uid) async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? v = p.getString(_pendingKey);
      if (v == null) return false;
      final List<String> parts = v.split('|');
      if (parts.first != uid) return false;
      return await declareAgeOver18(uid, parts.length > 1 ? parts[1] : 'register');
    } catch (_) {
      return false;
    }
  }

  // ── Keşfet kartları ──
  Future<void> saveBirthYear(String uid, int year) => db.collection('student_profiles').doc(uid).set(
        <String, dynamic>{'birthYear': year, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

  Future<void> dismissStatusPrompt(String uid) => db.collection('student_profiles').doc(uid).set(
        <String, dynamic>{'statusPromptDismissed': true, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );

  /// "Şimdi değil": bu cihazda 7 gün göstermez.
  static Future<int> snoozedUntil(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getInt(key) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> snooze(String key) async {
    try {
      await (await SharedPreferences.getInstance()).setInt(key, DateTime.now().millisecondsSinceEpoch + kBirthYearSnoozeMs);
    } catch (_) {}
  }
}
