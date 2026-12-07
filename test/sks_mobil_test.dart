// İP-SKS-M (Mobil): kurum (SKS) paneli — veri modelleri, yönlendirme, ekran akışı, metin anahtarları.
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:regipass/app/router.dart';
import 'package:regipass/core/constants.dart';
import 'package:regipass/domain/institution_panel.dart';
import 'package:regipass/domain/routing.dart';
import 'package:regipass/domain/staff_access.dart';
import 'package:regipass/features/institution/institution_screen.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/models/inbox_entry.dart';
import 'package:regipass/models/profiles.dart';
import 'package:regipass/services/institution_service.dart';
import 'package:regipass/state/providers.dart';

class _FakeUser implements User {
  _FakeUser(this.uid);
  @override
  final String uid;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final int _day = DateTime(2026, 12, 14, 18).millisecondsSinceEpoch;

Map<String, Object?> overviewData() => <String, Object?>{
      'institution': <String, Object?>{
        'name': 'Örnek Üniversitesi SKS',
        'university': 'Örnek Üniversitesi',
        'approvalRequired': true,
        'endsAtMs': DateTime(2027, 9, 1).millisecondsSinceEpoch,
        'active': true,
        'license': <String, Object?>{'maxClubs': 40, 'seatsUsed': 31, 'extraCapacity': 0, 'addons': <String>[]},
      },
      'clubs': <Object?>[
        <String, Object?>{'id': 'c1', 'name': 'Bilişim', 'events': 3},
        <String, Object?>{'id': 'c2', 'name': 'Tiyatro', 'events': 0},
      ],
      'events': <Object?>[
        <String, Object?>{'id': 'e1', 'title': 'Yapay Zekâ Günü', 'clubName': 'Bilişim', 'eventDateAtMs': _day, 'institutionApproval': 'pending', 'registered': 0, 'quota': 120},
        <String, Object?>{'id': 'e2', 'title': 'Bahar Oyunu', 'clubName': 'Tiyatro', 'eventDateAtMs': _day - 86400000, 'institutionApproval': 'rejected', 'institutionRejectReason': 'Salon dolu'},
        <String, Object?>{'id': 'e3', 'title': 'Kariyer Söyleşisi', 'clubName': 'Bilişim', 'eventDateAtMs': _day - 5 * 86400000, 'institutionApproval': 'approved', 'registered': 80, 'checkedIn': 60, 'certificates': 40},
        <String, Object?>{'id': 'e4', 'title': 'İptal', 'clubName': 'Bilişim', 'eventDateAtMs': _day, 'institutionApproval': 'pending', 'cancelled': true, 'registered': 99},
      ],
      'pending': 2,
    };

class _FakeService extends InstitutionService {
  _FakeService({this.insts = const <InstOption>[InstOption(id: 'i1', name: 'Örnek Üniversitesi SKS')]});
  final List<InstOption> insts;
  final List<String> calls = <String>[];

  @override
  Future<List<InstOption>> myInstitutions() async => insts;
  @override
  Future<InstOverview> overview(String id) async => InstOverview.fromMap(overviewData());
  @override
  Future<void> reviewEvent(String id, String eventId, {required bool approve, String reason = ''}) async =>
      calls.add('event:$eventId:${approve ? 'approve' : 'reject'}:$reason');
  @override
  Future<ClubApplications> clubApplications(String id) async => ClubApplications.fromMap(<String, Object?>{
        'pending': <Object?>[
          <String, Object?>{'id': 'k1', 'clubName': 'Fotoğrafçılık Kulübü', 'canReview': true, 'faculty': 'Güzel Sanatlar', 'presidentName': 'Ece Demir', 'emailMasked': 'e***@ornek.edu.tr', 'purpose': 'Kampüste fotoğraf yürüyüşleri.', 'submittedAtMs': _day},
        ],
        'decided': <Object?>[],
        'terms': <String, Object?>{'version': '2026-11', 'draft': false, 'text': <String, Object?>{'tr': 'Kulübün kurum kurallarına uyacağını onaylarım.', 'en': 'I confirm.'}},
      });
  @override
  Future<void> reviewClub(String id, String clubId, {required bool approve, String reason = '', String termsVersion = ''}) async =>
      calls.add('club:$clubId:${approve ? 'approve' : 'reject'}:$termsVersion');
}

Session _session(StaffAccess staff, {bool student = false}) => Session(
      isLoading: false,
      user: _FakeUser('u1'),
      appUser: student ? AppUser.fromMap('u1', <String, dynamic>{'role': UserRole.student, 'lastRole': UserRole.student}) : null,
      studentProfile: student ? StudentProfile.fromMap('u1', <String, dynamic>{'onboardingCompleted': true, 'phoneVerified': true}) : null,
      clubProfile: null,
      activeRole: student ? UserRole.student : null,
      staff: staff,
    );

Future<void> _pump(WidgetTester tester, _FakeService svc, {int tab = 0}) async {
  await tester.binding.setSurfaceSize(const Size(420, 1000));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      institutionServiceProvider.overrideWithValue(svc),
      currentUidProvider.overrideWithValue('u1'),
      sessionProvider.overrideWithValue(_session(const StaffAccess())),
      instInboxProvider.overrideWith((Ref ref) => Stream<List<InboxEntry>>.value(const <InboxEntry>[])),
    ],
    child: LanguageScope(language: 'tr', child: MaterialApp(home: InstitutionHomeScreen(initialTab: tab))),
  ));
  await _settle(tester);
}

/// Yükleme göstergeleri ve bildirim şeridi zamanlayıcıları yüzünden pumpAndSettle yerine sabit adım.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async => initializeDateFormatting('tr_TR'));

  group('modeller', () {
    test('genel bakış: iptaller sayılmaz, bekleyenler sıralı, lisans koltuğu', () {
      final InstOverview o = InstOverview.fromMap(overviewData());
      expect(<Object?>[o.clubs, o.activeClubs, o.liveEvents.length, o.registered, o.checkedIn, o.rate], <Object?>[2, 1, 3, 80, 60, 75]);
      expect(o.pending.map((InstEvent e) => e.id).toList(), <String>['e1', 'e2']); // önce bekleyen, sonra reddedilen
      expect(o.license!.usage, closeTo(31 / 40, 1e-9));
      expect(o.license!.full, isFalse);
      expect(o.daysLeft(DateTime(2027, 8, 30).millisecondsSinceEpoch), 2);
    });

    test('ekip açıkken aşama özeti karar düğmelerini belirler', () {
      InstEvent ev(Map<String, Object?> review) =>
          InstEvent.fromMap(<String, Object?>{'id': 'e', 'title': 't', 'institutionApproval': 'pending', 'review': review});
      expect(ev(<String, Object?>{'stage': 'sks', 'status': 'pending', 'canDecide': true}).canDecide, isTrue);
      expect(ev(<String, Object?>{'stage': 'advisor', 'status': 'pending', 'canDecide': false}).blockedKey, 'sks.ev.otherStage');
      expect(ev(<String, Object?>{'stage': 'sks', 'status': 'pending', 'formComplete': false}).blockedKey, 'sks.ev.formMissing');
      expect(InstEvent.fromMap(<String, Object?>{'id': 'e', 'title': 't', 'institutionApproval': 'pending'}).canDecide, isTrue);
      expect(InstEvent.fromMap(<String, Object?>{'id': 'e', 'title': 't', 'institutionApproval': 'pending', 'cancelled': true}).canDecide, isFalse);
    });

    test('kurum listesi, başvurular, taahhüt metni', () {
      expect(parseInstitutions(<String, Object?>{'rows': <Object?>[<String, Object?>{'id': 'i1', 'name': 'A', 'role': 'sks_admin'}, <String, Object?>{'name': 'x'}]}).single.role, 'sks_admin');
      final ClubApplications a = ClubApplications.fromMap(<String, Object?>{
        'pending': <Object?>[<String, Object?>{'id': 'k', 'clubName': 'K', 'clubFields': <Object?>['Sanat', 3], 'documents': <Object?>[<String, Object?>{}, <String, Object?>{}]}],
        'terms': <String, Object?>{'version': 'v1', 'text': <String, Object?>{'tr': 'Metin'}},
      });
      expect(<Object?>[a.pending.single.fields, a.pending.single.documents, a.terms.textIn('en')], <Object?>[<String>['Sanat'], 2, 'Metin']);
    });

    test('bildirim türleri, hata anahtarları, web bağlantısı', () {
      expect(<bool>[isInstitutionInboxKind('institution_event_pending'), isInstitutionInboxKind('inst_license_full'), isInstitutionInboxKind('event_reminder')], <bool>[true, true, false]);
      expect(instErrorKey('reason-required'), 'inst.reasonRequired');
      expect(instErrorKey('bilinmeyen'), 'inst.error');
      expect(instWebUrl('https://regipass.com', 'bulk'), 'https://regipass.com/kurum.html#toplu');
      expect(instWebUrl('https://regipass.com'), 'https://regipass.com/kurum.html');
    });
  });

  group('yönlendirme', () {
    test('kurum ekibinin yönetilen hesabı yalnız kurum panelini görür', () {
      final Session s = _session(const StaffAccess(managed: true, managedInstitutionId: 'i1'));
      expect(resolveRedirectUriForTest(s, Uri.parse(Routes.managedHome)), Routes.institutionHome);
      expect(resolveRedirectUriForTest(s, Uri.parse(Routes.studentHome)), Routes.institutionHome);
      expect(resolveRedirectUriForTest(s, Uri.parse(Routes.institutionHome)), isNull);
    });

    test('kişisel hesap kurum panelini kendi rolünden açabilir; misafir açamaz', () {
      expect(resolveRedirectUriForTest(_session(const StaffAccess(), student: true), Uri.parse(Routes.institutionHome)), isNull);
      const Session guest = Session(isLoading: false, user: null, appUser: null, studentProfile: null, clubProfile: null, activeRole: null);
      expect(resolveRedirectUriForTest(guest, Uri.parse(Routes.institutionHome)), Routes.landing);
    });
  });

  group('ekran', () {
    testWidgets('genel bakış: lisans, rakamlar, web bağlantıları', (WidgetTester tester) async {
      await _pump(tester, _FakeService());
      expect(find.text('Kurum paneli'), findsOneWidget);
      expect(find.text('Kulüp koltuğu: 31 / 40'), findsOneWidget);
      expect(find.text('Onay bekleyen etkinlikler (2)'), findsOneWidget);
      expect(find.byKey(const Key('instWeb-bulk')), findsOneWidget);
      expect(find.byKey(const Key('instSwitch')), findsNothing);
    });

    testWidgets('etkinlik: gerekçesiz ret engellenir, onay sunucuya gider', (WidgetTester tester) async {
      final _FakeService svc = _FakeService();
      await _pump(tester, svc, tab: 1);
      expect(find.text('Yapay Zekâ Günü'), findsOneWidget);
      await tester.tap(find.byKey(const Key('evReject-e1')));
      await _settle(tester);
      expect(find.text('Reddetmek için gerekçe yaz.'), findsOneWidget);
      expect(svc.calls, isEmpty);
      await tester.enterText(find.byKey(const Key('evReason-e1')), 'Salon müsait değil');
      await tester.tap(find.byKey(const Key('evReject-e1')));
      await _settle(tester);
      expect(svc.calls, <String>['event:e1:reject:Salon müsait değil']);
      await tester.tap(find.byKey(const Key('evApprove-e2')));
      await _settle(tester);
      expect(svc.calls.last, 'event:e2:approve:');
    });

    testWidgets('kulüp: onay taahhüt kutusu işaretlenmeden gitmez', (WidgetTester tester) async {
      final _FakeService svc = _FakeService();
      await _pump(tester, svc, tab: 2);
      await tester.tap(find.byKey(const Key('clubApprove-k1')));
      await _settle(tester);
      expect(tester.widget<FilledButton>(find.byKey(const Key('termsConfirm'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('termsCheck')));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('termsConfirm')));
      await _settle(tester);
      expect(svc.calls, <String>['club:k1:approve:2026-11']);
    });

    testWidgets('birden çok kurumda değiştirme düğmesi görünür', (WidgetTester tester) async {
      await _pump(tester, _FakeService(insts: const <InstOption>[InstOption(id: 'i1', name: 'A'), InstOption(id: 'i2', name: 'B')]));
      expect(find.byKey(const Key('instSwitch')), findsOneWidget);
    });
  });

  test('kurum ekranındaki tüm metin anahtarlarının TR + EN karşılığı var', () {
    final String src = File('lib/features/institution/institution_screen.dart').readAsStringSync() +
        File('lib/domain/institution_panel.dart').readAsStringSync();
    final Set<String> keys = <String>{
      for (final RegExpMatch m in RegExp(r"'((?:sks|inst)\.[A-Za-z0-9.]+)'").allMatches(src))
        if (!m.group(1)!.endsWith('.')) m.group(1)!,
      for (final String k in <String>['reports', 'bulk', 'campus', 'announcements']) 'sks.web.$k',
      for (final String k in <String>['inPerson', 'online', 'hybrid']) 'sks.ev.format.$k',
      for (final String k in <String>['approved', 'rejected', 'revoked']) 'sks.club.status.$k',
    };
    final List<String> missing = <String>[
      for (final String k in keys)
        for (final String lang in <String>['tr', 'en'])
          if (translate(k, language: lang) == k) '$lang:$k',
    ];
    expect(missing, isEmpty);
  });
}
