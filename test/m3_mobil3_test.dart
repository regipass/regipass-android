// İP-M3 (Mobil 3): kayıt formu, ayrılmış yer, kaydol-sil, telefonla bilet, fiş okutma.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/domain/door_gate.dart';
import 'package:regipass/domain/event_form.dart';
import 'package:regipass/domain/managed_staff.dart';
import 'package:regipass/domain/registration_state.dart';
import 'package:regipass/domain/ticket_code.dart';
import 'package:regipass/features/student/event_form_screen.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/models/event.dart';

EventForm sampleForm() => EventForm.fromMap(<String, dynamic>{
      'mode': 'direct',
      'intro': 'Atölye öncesi birkaç soru.',
      'notice': 'Cevaplar yalnız organizatörle paylaşılır.',
      'questions': <Object?>[
        <String, Object?>{'id': 'q1', 'type': 'single', 'label': 'Hangi oturum?', 'required': true, 'options': <Object?>[
          <String, Object?>{'id': 'o1', 'label': 'Sabah', 'quota': 30},
          <String, Object?>{'id': 'o2', 'label': 'Öğleden sonra'},
        ]},
        <String, Object?>{'id': 'q2', 'type': 'short', 'label': 'Sabah için not', 'showIf': <String, Object?>{'q': 'q1', 'any': <Object?>['o1']}},
        <String, Object?>{'id': 'q3', 'type': 'email', 'label': 'İletişim e-postası'},
        <String, Object?>{'id': 'q4', 'type': 'multi', 'label': 'İlgi alanları', 'maxPick': 1, 'options': <Object?>[
          <String, Object?>{'id': 'a', 'label': 'A'}, <String, Object?>{'id': 'b', 'label': 'B'},
        ]},
        <String, Object?>{'id': 'q5', 'type': 'number', 'label': 'Yaş', 'min': 18, 'max': 99},
        <String, Object?>{'id': 'q6', 'type': 'date', 'label': 'Tarih'},
        <String, Object?>{'id': 'q7', 'type': 'consent', 'label': 'Kuralları kabul ediyorum', 'required': true},
        <String, Object?>{'id': 'qx', 'type': 'bilinmeyen', 'label': 'atlanır'},
      ],
    });

void main() {
  group('kayıt formu kuralları (web form-core.js ile aynı)', () {
    test('ayrıştırma ve koşullu soru', () {
      final EventForm f = sampleForm();
      expect(f.questions.map((FormQuestion q) => q.id), <String>['q1', 'q2', 'q3', 'q4', 'q5', 'q6', 'q7']);
      expect(visibleQuestions(f, <String, Object?>{}).map((FormQuestion q) => q.id).contains('q2'), isFalse);
      expect(visibleQuestions(f, <String, Object?>{'q1': 'o1'}).map((FormQuestion q) => q.id).contains('q2'), isTrue);
      expect(f.needsWeb, isFalse);
      expect(EventForm.fromMap(<String, dynamic>{'questions': <Object?>[<String, Object?>{'id': 'f', 'type': 'file', 'label': 'CV', 'required': true}]}).needsWeb, isTrue);
    });

    test('doğrulama: zorunlu, e-posta, seçim sınırı, aralık, tarih; görünmeyen cevap atılır', () {
      final EventForm f = sampleForm();
      expect(validateAnswers(f, <String, Object?>{}).error, 'answer-required');
      final Map<String, Object?> ok = <String, Object?>{'q1': 'o2', 'q2': 'gizli', 'q7': true};
      final FormCheck c = validateAnswers(f, ok);
      expect(c.ok, isTrue);
      expect(c.answers.containsKey('q2'), isFalse);
      expect(validateAnswers(f, <String, Object?>{...ok, 'q3': 'yok'}).error, 'invalid-email');
      expect(validateAnswers(f, <String, Object?>{...ok, 'q3': 'Ali@Ornek.com'}).answers['q3'], 'ali@ornek.com');
      expect(validateAnswers(f, <String, Object?>{...ok, 'q4': <String>['a', 'b']}).error, 'too-many-picks');
      expect(validateAnswers(f, <String, Object?>{...ok, 'q5': '12'}).error, 'number-range');
      expect(validateAnswers(f, <String, Object?>{...ok, 'q5': '21,5'}).answers['q5'], 21.5);
      expect(validateAnswers(f, <String, Object?>{...ok, 'q6': '2026-02-30'}).error, 'invalid-answer');
      expect(formErrorKey('option-full'), 'ff.err.option-full');
      expect(formErrorKey('x'), 'ff.err.generic');
    });

    test('seçenek doluluğu', () {
      expect(fullOptionsFrom(<Map<String, dynamic>>[
        <String, dynamic>{'q': 'q1', 'o': 'o1', 'count': 30, 'quota': 30},
        <String, dynamic>{'q': 'q1', 'o': 'o2', 'count': 2, 'quota': 30},
      ]), <String>{'q1__o1'});
    });

    test('etkinlik form işareti okunur', () {
      expect(AppEvent.fromMap('e1', <String, dynamic>{'formEnabled': true}).formEnabled, isTrue);
      expect(AppEvent.fromMap('e1', <String, dynamic>{}).formEnabled, isFalse);
    });
  });

  testWidgets('form ekranı: zorunlu uyarısı, koşullu soru, dolu seçenek, gönderim', (WidgetTester tester) async {
    Map<String, Object?>? got;
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    await tester.pumpWidget(LanguageScope(
      language: 'tr',
      child: MaterialApp(
        home: Builder(builder: (BuildContext context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async => got = await openEventFormScreen(context, eventTitle: 'Atölye', form: sampleForm(), full: const <String>{'q1__o1'}),
                  child: const Text('aç'),
                ),
              ),
            )),
      ),
    ));
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sabah (dolu)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('efSubmit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('efErr-q1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ef-q1-o2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ef-q2')), findsNothing); // yalnız "Sabah" seçilince
    await tester.tap(find.byKey(const Key('ef-q7')));
    await tester.enterText(find.byKey(const Key('ef-q3')), 'ali@ornek.com');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('efSubmit')));
    await tester.pumpAndSettle();
    expect(got, <String, Object?>{'q1': 'o2', 'q3': 'ali@ornek.com', 'q7': true});
  });

  group('kapı', () {
    test('telefon özeti web ile aynı (FNV-1a, son 10 hane)', () {
      expect(phoneKeyOf('+90 555 111 22 33'), 'aa642c85');
      expect(phoneKeyOf('05551112233'), 'aa642c85');
      expect(phoneKeyOf('5321234567'), '99be413b');
      expect(phoneKeyOf('12345'), '');
    });

    test('telefonla arama; telefon cihaza yazılmaz', () {
      final GateRegistration a = GateRegistration.fromMap('e_a', <String, dynamic>{'eventId': 'e', 'studentId': 'a', 'studentPhone': '+905551112233'});
      final GateRegistration b = GateRegistration.fromMap('e_b', <String, dynamic>{'eventId': 'e', 'studentId': 'b', 'studentPhone': '+905321234567'});
      expect(a.toJson().containsKey('studentPhone'), isFalse);
      expect(a.toJson()['phoneKey'], 'aa642c85');
      expect(GateRegistration.fromMap('x', a.toJson()).phoneKey, 'aa642c85');
      expect(looksLikePhone('0555 111 22 33'), isTrue);
      expect(looksLikePhone('K7P2QX9A'), isFalse);
      expect(matchPhone(<GateRegistration>[a, b], '0532 123 45 67').registration?.studentId, 'b');
      expect(matchPhone(<GateRegistration>[a, b], '0500 000 00 00').status, TicketCodeMatch.none);
    });

    test('anahtarlar: yoklama 2. aşama eski bileti kapatır; linkEasy telefon aramasını açar', () {
      final GateFlags f = GateFlags()..apply(<String, dynamic>{'attendanceStrict': true, 'linkEasy': true});
      expect(<bool>[f.acceptLegacyTickets, f.phoneLookup], <bool>[false, true]);
      f.apply(null);
      expect(<bool>[f.acceptLegacyTickets, f.phoneLookup], <bool>[true, false]);
    });
  });

  group('kayıt düğmesi', () {
    test('ayrılmış yer: kalan dakikayla kaydol', () {
      final DateTime now = DateTime(2026, 12, 8, 12);
      final AppEvent ev = AppEvent.fromMap('e1', <String, dynamic>{
        'seatsFull': true,
        'deadlineAtMs': now.add(const Duration(days: 2)).millisecondsSinceEpoch,
        'eventDateAtMs': now.add(const Duration(days: 3)).millisecondsSinceEpoch,
      });
      final StudentRegistrationView v = studentRegistrationView(
        event: ev, registered: false, paymentPending: false, waitlisted: true, now: now,
        holdUntilMs: now.add(const Duration(minutes: 14, seconds: 10)).millisecondsSinceEpoch,
      );
      expect(v.primaryKey, 'registration.actions.registerHeld');
      expect(v.primaryAction, StudentPrimaryAction.register);
      expect(v.primaryParams['minutes'], 15);
      final StudentRegistrationView expired = studentRegistrationView(
        event: ev, registered: false, paymentPending: false, waitlisted: true, now: now,
        holdUntilMs: now.subtract(const Duration(minutes: 1)).millisecondsSinceEpoch,
      );
      expect(expired.primaryAction, StudentPrimaryAction.none);
    });
  });

  test('fiş sonuçları web ile aynı', () {
    expect(voucherResultKey('ok'), 'voucher.result.ok');
    expect(voucherResultTone('not-eligible'), 'warn');
    expect(voucherResultKey('bilinmeyen'), 'voucher.result.error');
    expect(voucherIcon('coffee'), '☕');
    expect(StaffScanMode.values.byName('voucher'), StaffScanMode.voucher);
  });

  test('yeni metinlerin TR + EN karşılığı var', () {
    final String src = <String>[
      'lib/features/student/event_form_screen.dart',
      'lib/domain/event_form.dart',
      'lib/features/student/student_dashboard_screen.dart',
      'lib/features/staff/managed_screens.dart',
      'lib/features/club/club_qr_checkin_screen.dart',
    ].map((String f) => File(f).readAsStringSync()).join('\n');
    final Set<String> keys = <String>{
      for (final RegExpMatch m in RegExp(r"'((?:ff|m3|voucher|registration|studentAppointments|gate\.manual)\.[A-Za-z0-9.-]+)'").allMatches(src))
        if (!m.group(1)!.endsWith('.')) m.group(1)!,
      for (final String e in kFormErrors) 'ff.err.$e',
      'ff.err.generic', 'm1.mg.target.voucher',
      for (final String r in <String>['ok', 'used-up', 'not-eligible', 'out-of-stock', 'staff-not-allowed', 'error']) 'voucher.result.$r',
    };
    final List<String> missing = <String>[
      for (final String k in keys)
        for (final String lang in <String>['tr', 'en'])
          if (translate(k, language: lang) == k) '$lang:$k',
    ];
    expect(missing, isEmpty);
  });
}
