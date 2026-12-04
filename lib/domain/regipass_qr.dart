/// İP-M1 (Mobil 1): uygulama içi QR okuyucusu her Regipass QR'ını tanır.
///
/// Web karşılıkları:
///   giriş / oturum      → EVAPPQR1 jetonu (checkin_qr.dart)
///   stant (pasaport)    → https://regipass.com/pasaport.html?e&s&t&k  (dönen kod)
///                          https://regipass.com/pasaport.html?e&s&q&k  (sabit, basılı QR)
///                          — js/modules/passport/passport-rules.js#parseStopParams
///   salon (çok salon)   → https://regipass.com/oturum.html?e&h&t&k
///                          — js/modules/halls/hall-rules.js#parseHallParams
///   etkinlik bağlantısı → `https://regipass.com/e/<kod>`
///   organizatör profili → `https://regipass.com/o/<kısa ad>`
///   görevli giriş QR'ı  → `https://regipass.com/gorevli-giris.html?t=<jeton>`
/// İmza / süre denetimi sunucuda; burada yalnız biçim tanınır.
library;

import 'checkin_qr.dart';

/// Kabul edilen alan adları (Universal / App Link ile aynı; eski web.app adresleri de).
const Set<String> kRegipassQrHosts = <String>{
  'regipass.com',
  'www.regipass.com',
  'eventapp-604a5.web.app',
  'eventapp-604a5.firebaseapp.com',
  'regipass-test.web.app',
};

enum RegipassQrKind { checkin, passportStop, hall, eventLink, organizer, managedLogin, otherRegipass, unknown }

class RegipassQr {
  const RegipassQr(this.kind, {this.payload, this.eventId = '', this.stopId = '', this.hallId = '', this.slot, this.sig = '', this.staticV, this.code = '', this.token = '', this.raw = ''});

  final RegipassQrKind kind;

  /// Giriş / oturum jetonunun çözülmüş yükü.
  final Map<String, dynamic>? payload;
  final String eventId;
  final String stopId;
  final String hallId;
  final int? slot;
  final String sig;

  /// Sabit (basılı) stant QR'ının sürümü; null → dönen kod.
  final int? staticV;

  /// Etkinlik bağlantısı kodu ya da organizatör kısa adı.
  final String code;

  /// Görevli giriş jetonu.
  final String token;
  final String raw;

  bool get isStaticStop => staticV != null;

  /// Stant / salon QR'ında imza eksikse (yalnız etkinlik açılır, mühür / giriş yok).
  bool get incomplete =>
      (kind == RegipassQrKind.passportStop && (stopId.isEmpty || sig.isEmpty)) ||
      (kind == RegipassQrKind.hall && (hallId.isEmpty || sig.isEmpty));
}

final RegExp _eventIdRe = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
final RegExp _shortIdRe = RegExp(r'^[a-z0-9]{1,16}$');
final RegExp _sigRe = RegExp(r'^[A-Za-z0-9_-]{16}$');
final RegExp _linkRe = RegExp(r'^[A-Za-z0-9-]{3,60}$');
final RegExp _handleRe = RegExp(r'^[a-z0-9][a-z0-9-]{1,18}[a-z0-9]$');
final RegExp _tokenRe = RegExp(r'^[A-Za-z0-9_-]{16,200}$');

RegipassQr classifyRegipassQr(String? rawValue) {
  final String raw = (rawValue ?? '').trim();
  if (raw.isEmpty) return const RegipassQr(RegipassQrKind.unknown);

  final Map<String, dynamic>? payload = parseCheckinQrToken(raw);
  if (payload != null) return RegipassQr(RegipassQrKind.checkin, payload: payload, raw: raw);

  final Uri? uri = Uri.tryParse(raw);
  if (uri == null || !uri.hasScheme || !(uri.scheme == 'https' || uri.scheme == 'http')) {
    return RegipassQr(RegipassQrKind.unknown, raw: raw);
  }
  if (!kRegipassQrHosts.contains(uri.host.toLowerCase())) return RegipassQr(RegipassQrKind.unknown, raw: raw);

  final List<String> seg = uri.pathSegments.where((String s) => s.isNotEmpty).toList();
  final String first = seg.isEmpty ? '' : seg.first.toLowerCase();
  final Map<String, String> q = uri.queryParameters;

  if (first == 'pasaport.html' || first == 'pasaport') {
    final String e = q['e'] ?? '';
    if (!_eventIdRe.hasMatch(e)) return RegipassQr(RegipassQrKind.otherRegipass, raw: raw);
    final String s = q['s'] ?? '';
    final String k = q['k'] ?? '';
    if (q.containsKey('q')) {
      final int? v = int.tryParse(q['q'] ?? '');
      if (!_shortIdRe.hasMatch(s) || v == null || v < 1 || !_sigRe.hasMatch(k)) return RegipassQr(RegipassQrKind.passportStop, eventId: e, raw: raw);
      return RegipassQr(RegipassQrKind.passportStop, eventId: e, stopId: s, staticV: v, sig: k, raw: raw);
    }
    final int? t = int.tryParse(q['t'] ?? '');
    if (!_shortIdRe.hasMatch(s) || t == null || !_sigRe.hasMatch(k)) return RegipassQr(RegipassQrKind.passportStop, eventId: e, raw: raw);
    return RegipassQr(RegipassQrKind.passportStop, eventId: e, stopId: s, slot: t, sig: k, raw: raw);
  }

  if (first == 'oturum.html' || first == 'oturum') {
    final String e = q['e'] ?? '';
    if (!_eventIdRe.hasMatch(e)) return RegipassQr(RegipassQrKind.otherRegipass, raw: raw);
    final String hId = q['h'] ?? '';
    final int? t = int.tryParse(q['t'] ?? '');
    final String k = q['k'] ?? '';
    if (!_shortIdRe.hasMatch(hId) || t == null || !_sigRe.hasMatch(k)) return RegipassQr(RegipassQrKind.hall, eventId: e, raw: raw);
    return RegipassQr(RegipassQrKind.hall, eventId: e, hallId: hId, slot: t, sig: k, raw: raw);
  }

  if (first == 'e' && seg.length >= 2) {
    String key = '';
    try {
      key = Uri.decodeComponent(seg[1]);
    } catch (_) {}
    if (_linkRe.hasMatch(key)) return RegipassQr(RegipassQrKind.eventLink, code: key, raw: raw);
  }

  if (first == 'o' && seg.length >= 2) {
    String h = '';
    try {
      h = Uri.decodeComponent(seg[1]).toLowerCase().replaceFirst('@', '');
    } catch (_) {}
    if (_handleRe.hasMatch(h)) return RegipassQr(RegipassQrKind.organizer, code: h, raw: raw);
  }

  if (first == 'gorevli-giris.html' || first == 'gorevli-giris') {
    final String t = q['t'] ?? '';
    if (_tokenRe.hasMatch(t)) return RegipassQr(RegipassQrKind.managedLogin, token: t, raw: raw);
  }

  return RegipassQr(RegipassQrKind.otherRegipass, raw: raw);
}

// ── Sonuç metinleri (web passport-rules.js / hall-rules.js ile aynı) ────────


/// Katılımcının stant QR'ı hata metni (web participantErrorKey).
String stopErrorKey(String? reason) {
  const List<String> known = <String>[
    'stop-code-expired', 'stop-not-found', 'event-cancelled', 'stamp-mode-staff',
    'static-qr-invalid', 'static-qr-rotated', 'static-qr-disabled', 'static-qr-outside-hours',
    'static-qr-needs-checkin',
  ];
  if (known.contains(reason)) return 'passport.err.$reason';
  if (reason == 'no-passport' || reason == 'plan-feature') return 'passport.noPassport';
  return 'voucher.err.generic';
}

const Map<String, String> _hallTone = <String, String>{
  'attended': 'ok', 'switched': 'ok',
  'already': 'warn', 'no-session-now': 'warn', 'not-eligible': 'warn', 'payment-pending': 'warn', 'code-ambiguous': 'warn',
  'not-registered': 'bad', 'invalid-ticket': 'bad', 'other-event': 'bad', 'code-not-found': 'bad',
};

String hallResultTone(String? result) => _hallTone[result] ?? 'bad';
String hallResultKey(String? result) => _hallTone.containsKey(result) ? 'hall.result.$result' : 'hall.result.error';

/// Katılımcının salon QR'ı hata metni (web hall-page.js ERRORS).
String hallErrorKey(String? reason) => switch (reason) {
      'hall-code-expired' => 'hall.err.hall-code-expired',
      'hall-not-found' => 'hall.err.hall-not-found',
      'no-halls' || 'plan-feature' => 'hall.noHalls',
      'event-cancelled' => 'voucher.err.event-cancelled',
      _ => 'voucher.err.generic',
    };

/// Stant QR'ı hata tonu (web passport-page.js errorTone).
String stopErrorTone(String? reason) =>
    const <String>['static-qr-needs-checkin', 'static-qr-outside-hours', 'stamp-mode-staff'].contains(reason) ? 'warn' : 'bad';

/// Görevlinin bilet okuttuğu sonuçlar (web passport-rules.js RESULT_TONE).
const Map<String, String> _passportTone = <String, String>{
  'stamped': 'ok', 'completed': 'ok', 'reward-given': 'ok',
  'already': 'warn', 'not-eligible': 'warn', 'not-complete': 'warn', 'payment-pending': 'warn', 'code-ambiguous': 'warn',
  'reward-already': 'bad', 'out-of-stock': 'bad', 'not-registered': 'bad', 'invalid-ticket': 'bad', 'other-event': 'bad', 'code-not-found': 'bad',
};
String passportResultTone(String? result) => _passportTone[result] ?? 'bad';
String passportResultKey(String? result) => _passportTone.containsKey(result) ? 'passport.result.$result' : 'passport.result.error';
