/// İP-G2: kullanıcının kendi hesabını silme talebi (30 gün bekler).
///
/// Sunucu: functions/adminAccounts.js `requestMyDeletion` / `cancelMyDeletion`.
/// Talep sonrası kayıtlar hemen bırakılır, `users/{uid}.pendingDeletion`
/// işaretlenir; 30 gün içinde giriş yapan kullanıcı geri alabilir. Süre
/// dolunca sunucu (purgeScheduledDeletions) her şeyi siler.
library;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'firebase_refs.dart';

class AccountDeletionException implements Exception {
  const AccountDeletionException(this.reason);

  /// Sunucunun `details.reason` değeri: `club-has-events`, `banned`,
  /// `recent-login-required`, `admin-scheduled` ya da boş.
  final String reason;

  @override
  String toString() => 'AccountDeletionException($reason)';
}

/// `requestMyDeletion` cevabı. `review-requested`: etkinliği olan organizatörün
/// talebi yönetici incelemesine alındı; hiçbir şey silinmedi, oturum açık kalır.
class AccountDeletionResult {
  const AccountDeletionResult({required this.status, this.purgeAfterMs});

  factory AccountDeletionResult.fromData(Map<String, dynamic> data) {
    final Object? ms = data['purgeAfterMs'];
    return AccountDeletionResult(
      status: data['status'] is String ? data['status'] as String : '',
      purgeAfterMs: ms is num ? ms.toInt() : null,
    );
  }

  final String status;
  final int? purgeAfterMs;

  bool get reviewRequested => status == 'review-requested';
}

class AccountDeletionService {
  const AccountDeletionService();

  /// Silme talebini bırakır.
  Future<AccountDeletionResult> requestMyDeletion() async {
    // Sunucu son 15 dakikada kimlik doğrulaması ister; yeniden doğrulamadan
    // sonra jetonu tazele ki `auth_time` güncel gitsin.
    await fbAuth.currentUser?.getIdToken(true);
    // clientVersion: sunucu, etkinliği olan organizatöre hata yerine
    // "inceleme talebi" döner (eski sürümler club-has-events almaya devam eder).
    final PackageInfo info = await PackageInfo.fromPlatform();
    final Map<String, dynamic> data = await _call(
      'requestMyDeletion',
      <String, Object>{'clientVersion': info.version},
    );
    return AccountDeletionResult.fromData(data);
  }

  Future<void> cancelMyDeletion() async {
    await _call('cancelMyDeletion');
  }

  Future<Map<String, dynamic>> _call(
    String name, [
    Map<String, Object> payload = const <String, Object>{},
  ]) async {
    try {
      final HttpsCallableResult<dynamic> result = await fbFunctions
          .httpsCallable(
            name,
            options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
          )
          .call(payload);
      final Object? data = result.data;
      return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (error) {
      final Object? details = error.details;
      final String reason = details is Map && details['reason'] is String
          ? details['reason'] as String
          : '';
      throw AccountDeletionException(reason);
    }
  }
}
