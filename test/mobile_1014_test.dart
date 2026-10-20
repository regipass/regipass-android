// 1.0.14: belge "İndir" → paylaşım sayfası, cinsiyet üçüncü seçenek,
// profil düzenlemede şehir/üniversite/bölüm normalleştirme, seçici sayfası.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:regipass/core/input_guard.dart';
import 'package:regipass/domain/gender.dart';
import 'package:regipass/domain/profile_location.dart';
import 'package:regipass/features/notifications/notification_providers.dart';
import 'package:regipass/features/shared/gender_picker.dart';
import 'package:regipass/features/shared/searchable_field.dart';
import 'package:regipass/features/student/student_certificates_screen.dart';
import 'package:regipass/features/student/student_providers.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/models/event.dart';
import 'package:regipass/services/certificate_service.dart';
import 'package:regipass/state/providers.dart';

Widget _app(Widget child, {String language = 'tr', List<Override> overrides = const <Override>[]}) =>
    ProviderScope(
      overrides: overrides,
      child: LanguageScope(
        language: language,
        child: MaterialApp(home: child),
      ),
    );

class _FakeCerts extends CertificateService {
  int downloads = 0;
  @override
  Future<CertificateFile> download(String eventId, {String? studentId}) async {
    downloads += 1;
    return const CertificateFile(path: '/tmp/regipass-test-belge.pdf', fileName: 'belge.pdf');
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('tr_TR');
    await initializeDateFormatting('en_US');
  });

  group('cinsiyet', () {
    testWidgets('üç seçenek: Erkek · Kadın · Belirtmek istemiyorum', (WidgetTester tester) async {
      String value = '';
      await tester.pumpWidget(_app(StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) => Scaffold(
          body: GenderPicker(value: value, onChanged: (String v) => setState(() => value = v)),
        ),
      )));

      expect(find.text('Erkek'), findsOneWidget);
      expect(find.text('Kadın'), findsOneWidget);
      expect(find.text('Belirtmek istemiyorum'), findsOneWidget);
      expect(find.text('Kız'), findsNothing);

      await tester.tap(find.text('Belirtmek istemiyorum'));
      await tester.pump();
      expect(value, Gender.unspecified);
      await tester.tap(find.text('Kadın'));
      await tester.pump();
      expect(value, Gender.female);
    });

    testWidgets('İngilizce metinler', (WidgetTester tester) async {
      await tester.pumpWidget(_app(
        Scaffold(body: GenderPicker(value: '', onChanged: (_) {})),
        language: 'en',
      ));
      expect(find.text('Male'), findsOneWidget);
      expect(find.text('Female'), findsOneWidget);
      expect(find.text('Prefer not to say'), findsOneWidget);
    });

    test('kayıtlı değer: unspecified korunur (yeniden seçtirmez), tanınmayan boş', () {
      expect(normalizeGender('unspecified'), Gender.unspecified);
      expect(normalizeGender(' Male '), Gender.male);
      expect(normalizeGender('female'), Gender.female);
      expect(normalizeGender(''), '');
      expect(normalizeGender('kiz'), '');
      expect(normalizeGender(null), '');
    });
  });

  group('profil konumu normalleştirme', () {
    test('şehir büyük/küçük harf, boşluk ve "Istanbul" yazımı kanoniğe oturur', () {
      for (final String raw in <String>['Istanbul', 'istanbul', ' İSTANBUL ', 'İstanbul']) {
        final ProfileLocation l = normalizeProfileLocation(city: raw, university: '');
        expect(l.city, 'İstanbul', reason: raw);
      }
    });

    test('üniversite ve bölüm de kanonik yazıma döner', () {
      final ProfileLocation l = normalizeProfileLocation(
        city: 'istanbul',
        university: 'istinye universitesi',
        department: 'bilgisayar muhendisligi',
      );
      expect(l.city, 'İstanbul');
      expect(l.university, 'İstinye Üniversitesi');
      expect(l.department, 'Bilgisayar Mühendisliği');
    });

    test('şehir tanınmıyorsa üniversiteden bulunur', () {
      final ProfileLocation l = normalizeProfileLocation(city: '', university: 'İstinye Üniversitesi');
      expect(l.city, 'İstanbul');
      expect(l.university, 'İstinye Üniversitesi');
    });

    test('eşleşmeyen değer silinmez, kırpılarak kalır', () {
      final ProfileLocation l = normalizeProfileLocation(
        city: ' Atlantis ',
        university: 'Hayali Üniversite',
        department: 'Uydurma Bölüm',
      );
      expect(l.city, 'Atlantis');
      expect(l.university, 'Hayali Üniversite');
      expect(l.department, 'Uydurma Bölüm');
    });
  });

  group('seçici sayfası', () {
    testWidgets('klavye kendiliğinden açılmaz, liste hemen görünür', (WidgetTester tester) async {
      String picked = '';
      await tester.pumpWidget(_app(Scaffold(
        body: SearchableField(
          label: 'Üniversite',
          value: '',
          options: const <String>['A Üniversitesi', 'B Üniversitesi', 'C Üniversitesi'],
          onSelected: (String v) => picked = v,
        ),
      )));
      await tester.tap(find.byType(SearchableField));
      await tester.pumpAndSettle();

      final TextField search = tester.widget<TextField>(find.byKey(const ValueKey<String>('searchable-picker-search')));
      expect(search.autofocus, isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('B Üniversitesi'), findsOneWidget);

      await tester.tap(find.text('B Üniversitesi'));
      await tester.pumpAndSettle();
      expect(picked, 'B Üniversitesi');
    });
  });

  group('belge indir', () {
    testWidgets('"İndir" görüntüleyici yerine sistem paylaşım sayfasını açar', (WidgetTester tester) async {
      final List<MethodCall> calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/share'),
        (MethodCall call) async {
          calls.add(call);
          return 'dev.fluttercommunity.plus/share/unavailable';
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('dev.fluttercommunity.plus/share'),
            null,
          ));

      final _FakeCerts certs = _FakeCerts();
      await tester.pumpWidget(_app(
        const StudentCertificatesScreen(),
        overrides: <Override>[
          currentUidProvider.overrideWithValue('s1'),
          unreadNotificationCountProvider.overrideWithValue(0),
          certificateServiceProvider.overrideWithValue(certs),
          studentCertificatesProvider.overrideWith(
            (Ref ref) => Stream<List<StudentCertificate>>.value(const <StudentCertificate>[]),
          ),
          studentNewCertificatesProvider.overrideWith(
            (Ref ref, String uid) => Stream<List<Map<String, Object?>>>.value(<Map<String, Object?>>[
              <String, Object?>{
                'code': 'RGP-ABCD-1234',
                'eventId': 'e1',
                'status': 'issued',
                'issuedAtMs': 1760000000000,
                'printed': <String, Object?>{'eventTitle': 'Zirve', 'clubName': 'Kulüp'},
              },
            ]),
          ),
        ],
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('cert-download-RGP-ABCD-1234')));
      await tester.pumpAndSettle();

      expect(certs.downloads, 1);
      expect(calls, hasLength(1));
      final Map<Object?, Object?> args = calls.single.arguments as Map<Object?, Object?>;
      expect(args['paths'], <String>['/tmp/regipass-test-belge.pdf']);
      expect(args['mimeTypes'], <String>['application/pdf']);
      // iPad balonu için kaynak dikdörtgen her zaman verilir.
      expect((args['originWidth']! as num) > 0, isTrue);
      // Görüntüleyici açılmadı.
      expect(find.byType(StudentCertificatesScreen), findsOneWidget);
      expect(find.text('Zirve'), findsOneWidget);
    });
  });

  group('öğrenci numarası yalnız rakam', () {
    testWidgets('yazılan/yapıştırılan metindeki rakam dışı karakterler atılır, 20 hane sınırı', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_app(Scaffold(
        body: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: digitsInput(InputLimits.studentNumber),
        ),
      )));

      await tester.enterText(find.byType(TextField), ' 2023-01/45 ab ');
      expect(controller.text, '20230145');

      await tester.enterText(find.byType(TextField), '1234567890123456789012345');
      expect(controller.text, '12345678901234567890');
    });

    test('kaydetme kontrolü: rakam dışı eski kayıt reddedilir', () {
      expect(isDigitsOnlyStudentNumber('20230145'), isTrue);
      expect(isDigitsOnlyStudentNumber(' 20230145 '), isTrue);
      expect(isDigitsOnlyStudentNumber('B2023-01'), isFalse);
      expect(isDigitsOnlyStudentNumber('2023 01'), isFalse);
      expect(isDigitsOnlyStudentNumber(''), isFalse);
    });

    test('uyarı metni TR + EN (web ile aynı anahtar)', () {
      expect(translate('studentInfo.feedback.invalidStudentNumber', language: 'tr'),
          'Öğrenci numarası yalnız rakamlardan oluşmalı.');
      expect(translate('studentInfo.feedback.invalidStudentNumber', language: 'en'),
          'Student number must contain digits only.');
    });
  });
}
