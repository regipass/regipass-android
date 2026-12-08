// Görev 2.1: mobil organizatör Hesabım küçüldü. Mağaza kuralları gereği hesap
// silme uygulamada kalır; paket yükseltme için dışarı yönlendiren yazı yoktur;
// ekip, görevli, paket ve profil düzenleme web'e bırakıldı.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/app/theme.dart';
import 'package:regipass/domain/plans.dart';
import 'package:regipass/features/club/club_account_screen.dart';
import 'package:regipass/features/shared/account_security.dart';
import 'package:regipass/features/shared/plan_widgets.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/core/constants.dart';
import 'package:regipass/models/profiles.dart';
import 'package:regipass/state/providers.dart';

const ClubProfile _profile = ClubProfile(
  uid: 'u1',
  email: 'kulup@ornek.com',
  firstName: 'Ayşe',
  lastName: 'Yılmaz',
  phone: '+905551112233',
  city: 'İstanbul',
  university: 'Boğaziçi Üniversitesi',
  clubName: 'Test Organizasyonu',
  clubField: 'Teknoloji',
  clubFields: <String>['Teknoloji'],
  clubPurpose: 'Amaç',
  clubContents: 'İçerik',
  logoUrl: '',
  logoPath: '',
  documentIssue: '',
  adminMessages: <AdminMessage>[],
  onboardingCompleted: true,
  clubStatus: ClubStatus.approved,
  banned: false,
  phoneVerified: true,
  hasPassword: true,
  documents: <String, Map<String, dynamic>>{},
  termsAccepted: true,
  termsAcceptedAtMs: null,
  marketingConsent: false,
);

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        sessionProvider.overrideWithValue(
          const Session(
            isLoading: false,
            user: null,
            appUser: null,
            studentProfile: null,
            clubProfile: _profile,
            activeRole: null,
          ),
        ),
        myPlanProvider.overrideWith(
          (Ref ref) async => const PlanSummary(enabled: true),
        ),
      ],
      child: LanguageScope(
        language: 'tr',
        child: MaterialApp(theme: buildRegipassTheme(), home: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String t(String k) => translate(k, language: 'tr');

void main() {
  testWidgets('organizatör Hesabım: hesap silme görünür', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const ClubAccountScreen());
    expect(find.byType(AccountSecurityCard), findsOneWidget);
    expect(
      find.text(t('accountSecurity.deleteAccount')),
      findsOneWidget,
    );
  });

  testWidgets('organizatör Hesabım: paket yükseltme e-postası yok', (
    WidgetTester tester,
  ) async {
    await _pump(tester, const ClubAccountScreen());
    expect(find.textContaining('product@regipass.com'), findsNothing);
    // Paket kartının kendisi de (başka yerde kullanılsa bile) yazıyı göstermez.
    await _pump(tester, const Scaffold(body: PlanSummaryCard()));
    expect(find.textContaining('product@regipass.com'), findsNothing);
  });

  testWidgets(
    'organizatör Hesabım: ekip ve görevli bölümü yok, web kartı var',
    (WidgetTester tester) async {
      await _pump(tester, const ClubAccountScreen());
      expect(find.byType(PlanSummaryCard), findsNothing);
      expect(find.text(t('plan.card.title')), findsNothing);
      expect(find.text(t('clubAccount.edit')), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.text(t('clubAccount.manageOnWeb')), findsOneWidget);
      expect(find.byKey(const Key('clubManageOnWebCard')), findsOneWidget);
      // Çıkış kalır.
      expect(find.text(t('common.logout')), findsWidgets);
    },
  );

  test('yeni metin TR ve EN var, "kulüp" geçmez', () {
    for (final String lang in <String>['tr', 'en']) {
      final String v = translate('clubAccount.manageOnWeb', language: lang);
      expect(v, isNot('clubAccount.manageOnWeb'));
      expect(v.toLowerCase(), isNot(contains('kulüp')));
      // Apple 3.1.1: web kartı metninde paket / plan geçmez.
      final String body = translate('clubAccount.manageOnWeb.body', language: lang).toLowerCase();
      expect(body, isNot(contains('paket')));
      expect(body, isNot(contains('plan')));
    }
  });
}
