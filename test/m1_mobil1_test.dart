// İP-M1 (Mobil 1): QR tanıma, görevli kuralları, görevli yönlendirmesi, metin anahtarları.
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/app/router.dart';
import 'package:regipass/domain/checkin_qr.dart';
import 'package:regipass/domain/managed_staff.dart';
import 'package:regipass/domain/regipass_qr.dart';
import 'package:regipass/domain/routing.dart';
import 'package:regipass/domain/staff_access.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/state/providers.dart';

class _FakeUser implements User {
  _FakeUser(this.uid);
  @override
  final String uid;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const String sig = 'AbCdEfGhIjKlMnOp';

void main() {
  group('QR tanıma', () {
    test('giriş / oturum jetonu', () {
      final String token = createCheckinQrToken(<String, dynamic>{'type': 'event-entry', 'eventId': 'ev1'});
      final RegipassQr q = classifyRegipassQr(buildCheckinQrUrl(token));
      expect(q.kind, RegipassQrKind.checkin);
      expect(q.payload!['eventId'], 'ev1');
    });

    test('stant QR: dönen kod ve sabit QR; eksik imza → incomplete', () {
      final RegipassQr r = classifyRegipassQr('https://regipass.com/pasaport.html?e=ev1&s=s1&t=123&k=$sig');
      expect(<Object?>[r.kind, r.eventId, r.stopId, r.slot, r.isStaticStop, r.incomplete], <Object?>[RegipassQrKind.passportStop, 'ev1', 's1', 123, false, false]);
      final RegipassQr st = classifyRegipassQr('https://regipass.com/pasaport.html?e=ev1&s=s2&q=3&k=$sig');
      expect(<Object?>[st.isStaticStop, st.staticV, st.slot], <Object?>[true, 3, null]);
      expect(classifyRegipassQr('https://regipass.com/pasaport.html?e=ev1&s=s1&t=1&k=short').incomplete, isTrue);
      expect(classifyRegipassQr('https://eventapp-604a5.web.app/pasaport.html?e=ev1&s=s1&t=1&k=$sig').kind, RegipassQrKind.passportStop);
    });

    test('salon QR', () {
      final RegipassQr h = classifyRegipassQr('https://regipass.com/oturum.html?e=ev9&h=h2&t=55&k=$sig');
      expect(<Object?>[h.kind, h.eventId, h.hallId, h.slot], <Object?>[RegipassQrKind.hall, 'ev9', 'h2', 55]);
    });

    test('etkinlik bağlantısı, organizatör profili, görevli giriş QR\'ı', () {
      expect(classifyRegipassQr('https://regipass.com/e/kariyer-2027').code, 'kariyer-2027');
      final RegipassQr o = classifyRegipassQr('https://regipass.com/o/bilisim');
      expect(<Object?>[o.kind, o.code], <Object?>[RegipassQrKind.organizer, 'bilisim']);
      final RegipassQr m = classifyRegipassQr('https://regipass.com/gorevli-giris.html?t=abcdefghijklmnopqrstuvwx');
      expect(<Object?>[m.kind, m.token], <Object?>[RegipassQrKind.managedLogin, 'abcdefghijklmnopqrstuvwx']);
    });

    test('yabancı adres ve düz metin tanınmaz; başka Regipass sayfası "tarayıcıda aç"', () {
      expect(classifyRegipassQr('https://example.com/pasaport.html?e=ev1').kind, RegipassQrKind.unknown);
      expect(classifyRegipassQr('merhaba').kind, RegipassQrKind.unknown);
      expect(classifyRegipassQr('https://regipass.com/fis.html?e=1').kind, RegipassQrKind.otherRegipass);
    });

    test('sonuç tonları ve anahtarları web ile aynı', () {
      expect(passportResultTone('completed'), 'ok');
      expect(passportResultTone('already'), 'warn');
      expect(passportResultKey('x'), 'passport.result.error');
      expect(hallResultTone('no-session-now'), 'warn');
      expect(hallResultKey('switched'), 'hall.result.switched');
      expect(stopErrorKey('static-qr-outside-hours'), 'passport.err.static-qr-outside-hours');
      expect(stopErrorKey('plan-feature'), 'passport.noPassport');
      expect(stopErrorTone('stamp-mode-staff'), 'warn');
      expect(hallErrorKey('no-halls'), 'hall.noHalls');
    });
  });

  group('görevli', () {
    test('kullanıcı adı biçimi (e-postadan ayrım)', () {
      expect(parseManagedUsername(' Bilisim@Kapi1 '), 'bilisim@kapi1');
      expect(parseManagedUsername('ali@ornek.com'), isNull);
      expect(parseManagedUsername('ab@x'), isNull);
    });

    test('rol bağlantıları web roleLinks ile aynı', () {
      final StaffLinks gate = roleLinks('gate');
      expect(<bool>[gate.door, gate.passportStamp, gate.passportReward, gate.halls, gate.workshops], <bool>[true, true, true, true, true]);
      final StaffLinks stand = roleLinks('stand');
      expect(<bool>[stand.door, stand.passportStamp, stand.passportReward, stand.halls], <bool>[false, true, false, false]);
      expect(roleLinks('trainer').workshops, isTrue);
      expect(roleLinks('prize').passportReward, isTrue);
      expect(roleLinks('voucher').passportStamp, isFalse);
    });

    test('bilet yükü → ticket; başka etkinlik / bilet değil', () {
      final ({Map<String, Object?>? ticket, String? error}) ok = ticketFromPayload(<String, dynamic>{'type': 'event-checkin', 'studentId': 's1', 'eventId': 'ev1', 'c': 'K7'}, 'ev1');
      expect(ok.ticket, <String, Object?>{'studentId': 's1', 'eventId': 'ev1', 'c': 'K7'});
      expect(ticketFromPayload(<String, dynamic>{'type': 'event-checkin', 'studentId': 's1', 'eventId': 'ev2'}, 'ev1').error, 'other-event');
      expect(ticketFromPayload(<String, dynamic>{'type': 'event-entry'}, 'ev1').error, 'invalid-ticket');
      expect(workshopScanTone('not-in-list'), 'warn');
      expect(managedErrorKey('login-locked'), 'mg.err.login-locked');
      expect(managedErrorKey('?'), 'mg.err.generic');
    });

    test('belirteç etiketleri: yönetilen hesap, kurum hesabı', () {
      final StaffAccess a = StaffAccess.fromClaims(<String, dynamic>{'managed': true, 'clubId': 'c1', 'handle': 'bilisim@kapi1'});
      expect(<Object?>[a.managed, a.managedClubId, a.managedHandle, a.managedElsewhere, a.isStaff], <Object?>[true, 'c1', 'bilisim@kapi1', false, false]);
      // İP-SKS-M: kurum ekibi hesabı mobilde kurum panelini açar; birim hesabı web'de kalır.
      final StaffAccess inst = StaffAccess.fromClaims(<String, dynamic>{'managed': true, 'institutionId': 'i1'});
      expect(<Object?>[inst.managedElsewhere, inst.managedInstitution, inst.managedInstitutionId], <Object?>[false, true, 'i1']);
      expect(StaffAccess.fromClaims(<String, dynamic>{'managed': true, 'institutionId': 'i1', 'unit': true}).managedElsewhere, isTrue);
      expect(StaffAccess.fromClaims(<String, dynamic>{'role': 'admin'}).managed, isFalse);
    });

    test('yönlendirme: görevli yalnız görevli ekranlarını görür; giriş ekranı herkese açık', () {
      final Session managed = Session(
        isLoading: false,
        user: _FakeUser('m1'),
        appUser: null,
        studentProfile: null,
        clubProfile: null,
        activeRole: null,
        staff: const StaffAccess(managed: true, managedClubId: 'c1', managedHandle: 'bilisim@kapi1'),
      );
      expect(resolveRedirectUriForTest(managed, Uri.parse(Routes.studentHome)), Routes.managedHome);
      expect(resolveRedirectUriForTest(managed, Uri.parse(Routes.landing)), Routes.managedHome);
      expect(resolveRedirectUriForTest(managed, Uri.parse(Routes.managedHome)), isNull);
      expect(resolveRedirectUriForTest(managed, Uri.parse('${Routes.managedTicketScan}?eventId=e1&mode=hall')), isNull);
      const Session guest = Session(isLoading: false, user: null, appUser: null, studentProfile: null, clubProfile: null, activeRole: null);
      expect(resolveRedirectUriForTest(guest, Uri.parse(Routes.managedLogin)), isNull);
      expect(resolveRedirectUriForTest(guest, Uri.parse(Routes.managedHome)), Routes.landing);
    });
  });

  test('yeni ekranlardaki tüm metin anahtarlarının TR + EN karşılığı var', () {
    final List<String> files = <String>[
      'lib/features/student/workshops_card.dart',
      'lib/features/staff/managed_screens.dart',
      'lib/features/student/student_qr_checkin_screen.dart',
      'lib/features/landing/login_screen.dart',
      'lib/domain/workshops.dart',
      'lib/domain/managed_staff.dart',
      'lib/domain/regipass_qr.dart',
    ];
    final RegExp re = RegExp(r"'((?:ws|mg|m1|passport|hall|staff|voucher)\.[A-Za-z0-9.-]+)'");
    final Set<String> keys = <String>{};
    for (final String f in files) {
      for (final RegExpMatch m in re.allMatches(File(f).readAsStringSync())) {
        final String k = m.group(1)!;
        if (k.endsWith('.')) continue; // önek
        keys.add(k);
      }
    }
    // Kod içinde birleştirilen anahtarlar
    for (final String r in <String>['stamped', 'completed', 'reward-given', 'already', 'not-eligible', 'not-complete', 'payment-pending', 'code-ambiguous', 'reward-already', 'out-of-stock', 'not-registered', 'invalid-ticket', 'other-event', 'code-not-found', 'error']) {
      keys.add('passport.result.$r');
    }
    for (final String r in <String>['attended', 'switched', 'already', 'no-session-now', 'not-eligible', 'payment-pending', 'code-ambiguous', 'not-registered', 'invalid-ticket', 'other-event', 'code-not-found', 'error']) {
      keys.add('hall.result.$r');
    }
    for (final String r in <String>['invalid-credentials', 'account-disabled', 'account-expired', 'club-unavailable', 'token-used', 'token-expired', 'token-invalid', 'managed-staff-off', 'rate-limited', 'login-locked', 'username-format', 'generic']) {
      keys.add('mg.err.$r');
    }
    for (final String m in <String>['passport', 'hall', 'workshop']) {
      keys.add('m1.mg.target.$m');
    }
    for (final String role in <String>['gate', 'assistant', 'stand', 'trainer', 'voucher', 'prize']) {
      keys.add('staff.role.$role');
    }
    final List<String> missing = <String>[
      for (final String k in keys)
        for (final String lang in <String>['tr', 'en'])
          if (translate(k, language: lang) == k) '$lang:$k',
    ];
    expect(missing, isEmpty);
  });
}
