/// İP-M1 (Mobil 1): görevli girişi (yönetilen hesap) + görevlinin bilet okutması.
/// Web karşılığı: js/modules/staff/managed-api.js (managedStaffSignIn / managedStaffQrSignIn
/// → signInWithCustomToken), js/pages/passport-scan.js, hall-scan.js, workshop-scan.js.
library;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/managed_staff.dart';
import 'firebase_refs.dart';
import 'participant_scan_service.dart';

/// Sunucunun ret nedeni (ayrıntısıyla).
class ManagedSignInError implements Exception {
  const ManagedSignInError(this.reason, [this.details = const <String, dynamic>{}]);
  final String reason;
  final Map<String, dynamic> details;
}

class ManagedStaffService {
  ManagedStaffService({this.functionsOverride, this.authOverride});
  final FirebaseFunctions? functionsOverride;
  final FirebaseAuth? authOverride;
  FirebaseFunctions get _fn => functionsOverride ?? fbFunctions;
  FirebaseAuth get _auth => authOverride ?? fbAuth;

  Future<void> _signInWith(String name, Map<String, Object?> data) async {
    String token;
    try {
      final HttpsCallableResult<Object?> r = await _fn
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
          .call(data);
      final Object? raw = r.data;
      token = raw is Map ? '${raw['token'] ?? ''}' : '';
    } on FirebaseFunctionsException catch (e) {
      final Object? det = e.details;
      final Map<String, dynamic> details = det is Map ? Map<String, dynamic>.from(det) : <String, dynamic>{};
      throw ManagedSignInError('${details['reason'] ?? 'generic'}', details);
    }
    if (token.isEmpty) throw const ManagedSignInError('generic');
    // Açık başka bir oturum varsa önce kapatılır (web managed-login.js ile aynı).
    if (_auth.currentUser != null) {
      try {
        await _auth.signOut();
      } catch (_) {}
    }
    await _auth.signInWithCustomToken(token);
  }

  /// Kullanıcı adı (anaad@altad) + şifre.
  Future<void> signIn(String username, String password) async {
    final String? u = parseManagedUsername(username);
    if (u == null) throw const ManagedSignInError('username-format');
    if (password.length < 12) throw const ManagedSignInError('invalid-credentials');
    await _signInWith('managedStaffSignIn', <String, Object?>{'username': u, 'password': password});
  }

  /// Organizatörün ekranındaki 2 dakikalık giriş QR'ı.
  Future<void> signInWithQr(String token) => _signInWith('managedStaffQrSignIn', <String, Object?>{'t': token});

  // ── Bilet okutma ────────────────────────────────────────────────────────
  Future<ScanCallResult> _call(String name, Map<String, Object?> data) async {
    try {
      final HttpsCallableResult<Object?> r = await _fn
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 12)))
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

  /// [targetId]: durak / salon / atölye kimliği; pasaportta 'reward' → ödül masası.
  /// [input]: { ticket: {...} } ya da { code: 'ABC123' }.
  Future<ScanCallResult> ticketScan(StaffScanMode mode, String eventId, String targetId, Map<String, Object?> input) {
    switch (mode) {
      case StaffScanMode.passport:
        return targetId == kRewardTarget
            ? _call('givePassportReward', <String, Object?>{'eventId': eventId, ...input})
            : _call('stampPassportByTicket', <String, Object?>{'eventId': eventId, 'stopId': targetId, ...input});
      case StaffScanMode.hall:
        return _call('hallCheckInByTicket', <String, Object?>{'eventId': eventId, 'hallId': targetId, ...input});
      case StaffScanMode.workshop:
        return _call('workshopCheckIn', <String, Object?>{'eventId': eventId, 'workshopId': targetId, ...input});
      case StaffScanMode.voucher: // İP-M3: fiş (karar sunucuda: çift kullanım, saat, stok, grup)
        return _call('redeemVoucher', <String, Object?>{'eventId': eventId, 'typeId': targetId, 'device': 'Uygulama', ...input});
    }
  }
}

/// Pasaport okutmada "ödül masası" seçeneği.
const String kRewardTarget = '__reward__';
