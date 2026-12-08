/// İP-M1 (Mobil 1): görevli girişi ve görevli ekranı — saf kurallar.
/// Web karşılığı: js/modules/staff/managed-rules.js (parseManagedUsername, roleLinks),
/// js/pages/managed-login.js#errorText, js/modules/workshops/workshop-rules.js (scanResultKey/scanTone).
library;

final RegExp _orgRe = RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,18})[a-z0-9]$');
final RegExp _subRe = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,18}[a-z0-9])?$');
final RegExp _usernameRe = RegExp(r'^([a-z0-9-]{3,20})@([a-z0-9-]{1,20})$');

/// "anaad@altad" → kullanıcı adı (geçersizse null). E-postadan ayrım: alt adda nokta yok.
String? parseManagedUsername(String input) {
  final RegExpMatch? m = _usernameRe.firstMatch(input.trim().toLowerCase());
  if (m == null) return null;
  final String org = m.group(1)!, sub = m.group(2)!;
  if (!_orgRe.hasMatch(org) || !_subRe.hasMatch(sub) || sub.contains('--')) return null;
  return '$org@$sub';
}

/// Görevli girişi hata metni anahtarı.
String managedErrorKey(String? reason) {
  const List<String> known = <String>[
    'invalid-credentials', 'account-disabled', 'account-expired', 'club-unavailable', 'token-used', 'token-expired',
    'token-invalid', 'managed-staff-off', 'rate-limited', 'login-locked', 'username-format',
  ];
  return known.contains(reason) ? 'mg.err.$reason' : 'mg.err.generic';
}

/// Rolün görevli ekranında açtığı okutmalar (web roleLinks ile aynı).
class StaffLinks {
  const StaffLinks({
    required this.door,
    required this.vouchers,
    required this.passportStamp,
    required this.passportReward,
    required this.standScreen,
    required this.halls,
    required this.workshops,
    required this.announce,
  });
  final bool door;
  final bool vouchers;
  final bool passportStamp;
  final bool passportReward;
  final bool standScreen;
  final bool halls;
  final bool workshops;
  final bool announce;
}

StaffLinks roleLinks(String role) {
  final bool lead = role == 'gate' || role == 'assistant';
  return StaffLinks(
    door: lead,
    vouchers: lead || role == 'voucher',
    passportStamp: lead || role == 'stand',
    passportReward: lead || role == 'prize',
    standScreen: lead || role == 'stand',
    halls: lead,
    workshops: lead || role == 'trainer',
    announce: lead,
  );
}

/// Görevlinin bilet okuttuğu üç kip.
enum StaffScanMode { passport, hall, workshop, voucher } // İP-M3: + fiş

/// Atölye yoklaması sonucu (web workshop-rules.js#scanResultKey / scanTone).
const Map<String, String> _wsScan = <String, String>{
  'attended': 'ws.scan.r.attended', 'already': 'ws.scan.r.already', 'not-in-list': 'ws.scan.r.notInList',
  'not-registered': 'ws.scan.r.notRegistered', 'payment-pending': 'ws.scan.r.paymentPending', 'full': 'ws.scan.r.full',
  'invalid-ticket': 'ws.scan.r.invalidTicket', 'other-event': 'ws.scan.r.otherEvent', 'code-not-found': 'ws.scan.r.codeNotFound',
  'code-ambiguous': 'ws.scan.r.codeAmbiguous',
};
String workshopScanResultKey(String? result) => _wsScan[result] ?? 'ws.err.generic';
String workshopScanTone(String? result) {
  if (result == 'attended') return 'ok';
  if (result == 'already' || result == 'not-in-list' || result == 'full') return 'warn';
  return 'bad';
}

/// Katılımcı biletinin QR yükü → sunucuya giden `ticket` (web handleRaw ile aynı).
/// Bilet QR'ı değilse ya da başka etkinliğinse sonuç kodu döner.
({Map<String, Object?>? ticket, String? error}) ticketFromPayload(Map<String, dynamic>? payload, String eventId) {
  if (payload == null || payload['type'] != 'event-checkin' || '${payload['studentId'] ?? ''}'.isEmpty) {
    return (ticket: null, error: 'invalid-ticket');
  }
  final String pe = '${payload['eventId'] ?? ''}';
  if (pe.isNotEmpty && pe != eventId) return (ticket: null, error: 'other-event');
  return (ticket: <String, Object?>{'studentId': '${payload['studentId']}', 'eventId': pe.isEmpty ? eventId : pe, 'c': '${payload['c'] ?? ''}'}, error: null);
}

// ── İP-M3: fiş okutma (web voucher-rules.js#RESULT_TONE / voucherResultKey) ──
const Map<String, String> _voucherTone = <String, String>{
  'ok': 'ok', 'used-up': 'bad', 'not-eligible': 'warn', 'not-started': 'warn', 'ended': 'bad',
  'out-of-stock': 'bad', 'not-registered': 'bad', 'invalid-ticket': 'bad', 'payment-pending': 'warn',
  'other-event': 'bad', 'code-not-found': 'bad', 'code-ambiguous': 'warn', 'not-in-group': 'warn', 'staff-not-allowed': 'bad',
};
String voucherResultTone(String? r) => _voucherTone[r] ?? 'bad';
String voucherResultKey(String? r) => _voucherTone.containsKey(r) ? 'voucher.result.$r' : 'voucher.result.error';

const Map<String, String> kVoucherIcons = <String, String>{
  'meal': '🍽️', 'coffee': '☕', 'photo': '📸', 'gift': '🎁', 'drink': '🥤', 'other': '🎟️',
  'snack': '🥪', 'parking': '🅿️', 'shirt': '👕', 'ticket': '🎫',
};
String voucherIcon(String icon) => kVoucherIcons[icon] ?? kVoucherIcons['other']!;
