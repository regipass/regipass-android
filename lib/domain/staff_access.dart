/// Yönetim oturumu (İP-M1) — js/modules/admin/staff-session.js karşılığı.
///
/// Yönetici yetkisi artık e-posta adresinden (eski "a" / a@regipass.app)
/// DEĞİL, sunucunun verdiği rol etiketinden (custom claim) gelir:
///   role: 'admin'   → tam yetki
///   role: 'support' → yalnızca görür
/// Ayrıca oturum doğrulayıcı uygulama koduyla (TOTP) açılmış olmalıdır.
/// firestore.rules#isAdmin / isStaff ve functions/adminAccounts.js aynı iki
/// şartı arar; buradaki kontrol yalnızca doğru ekranı göstermek içindir.
library;

const List<String> kStaffRoles = <String>['admin', 'support'];

enum StaffAccessState {
  /// Rol var + oturum kodla açılmış.
  ready,

  /// Rol var ama oturum kodsuz (doğrulayıcı henüz kurulmamış).
  needsSetup,

  /// Yönetim hesabı değil.
  notStaff,
}

class StaffAccess {
  const StaffAccess({this.role, this.hasTotp = false, this.managed = false, this.managedClubId = '', this.managedHandle = '', this.managedElsewhere = false, this.managedInstitutionId = ''});

  static const StaffAccess none = StaffAccess();

  /// ID token iddialarından (`IdTokenResult.claims`) okur.
  factory StaffAccess.fromClaims(Map<String, dynamic>? claims) {
    final Object? rawRole = claims?['role'];
    final String? role = rawRole is String && kStaffRoles.contains(rawRole)
        ? rawRole
        : null;
    final Object? firebase = claims?['firebase'];
    final bool totp =
        firebase is Map && firebase['sign_in_second_factor'] == 'totp';
    // İP-M1: yönetilen görevli hesabı (functions/managedStaff.js → { managed, clubId, handle }).
    // Kurum ekibi (institutionId) ve birim (unit) hesapları web panelinde çalışır.
    final bool managed = claims?['managed'] == true;
    // İP-SKS-M: kurum ekibi hesabı artık mobilde kurum panelini açar; birim hesabı web'de kalır.
    final bool unit = managed && claims?['unit'] == true;
    final String instId = managed && !unit && claims?['institutionId'] is String ? claims!['institutionId'] as String : '';
    final bool elsewhere = unit;
    return StaffAccess(
      role: role,
      hasTotp: totp,
      managed: managed,
      managedClubId: managed ? '${claims?['clubId'] ?? ''}' : '',
      managedHandle: managed ? '${claims?['handle'] ?? ''}' : '',
      managedElsewhere: elsewhere,
      managedInstitutionId: instId,
    );
  }

  final String? role;
  final bool hasTotp;

  /// İP-M1: organizatörün açtığı görevli hesabı (anaad@altad). Yalnız görevli ekranını görür.
  final bool managed;
  final String managedClubId;
  final String managedHandle;

  /// Kurum ekibi / birim hesabı (mobilde görevli ekranı yerine "web'de aç" notu).
  final bool managedElsewhere;

  /// İP-SKS-M: kurum ekibinin yönetilen hesabı (institutionId) → mobilde kurum paneli.
  final String managedInstitutionId;
  bool get managedInstitution => managedInstitutionId.isNotEmpty;

  StaffAccessState get state {
    if (role == null) return StaffAccessState.notStaff;
    return hasTotp ? StaffAccessState.ready : StaffAccessState.needsSetup;
  }

  /// Yönetim paneline girebilir (yönetici ya da destek, kodla açılmış oturum).
  bool get isStaff => state == StaffAccessState.ready;

  /// Yazma işlemleri (engelle, onayla, duyuru) yalnızca yönetici.
  bool get canWrite => isStaff && role == 'admin';

  @override
  bool operator ==(Object other) =>
      other is StaffAccess &&
      other.role == role &&
      other.hasTotp == hasTotp &&
      other.managed == managed &&
      other.managedClubId == managedClubId &&
      other.managedHandle == managedHandle &&
      other.managedElsewhere == managedElsewhere &&
      other.managedInstitutionId == managedInstitutionId;

  @override
  int get hashCode => Object.hash(role, hasTotp, managed, managedClubId, managedHandle, managedElsewhere, managedInstitutionId);
}

/// 6 haneli kod: boşluklar atılır, yalnızca rakam kabul edilir. Değilse ''.
String normalizeTotpCode(String? value) {
  final String digits = (value ?? '').replaceAll(RegExp(r'\s+'), '');
  return RegExp(r'^\d{6}$').hasMatch(digits) ? digits : '';
}
