// İP-M2 (Mobil 2): duyurular, katalog damgası, profil durumu, okul e-postası, doğum yılı, 18+.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/domain/announcements.dart';
import 'package:regipass/domain/plans.dart';
import 'package:regipass/domain/profile_status.dart';
import 'package:regipass/l10n/app_strings.dart';
import 'package:regipass/models/event.dart';
import 'package:regipass/services/registration_service.dart';
import 'package:regipass/domain/registration_capacity.dart';

void main() {
  group('duyurular', () {
    test('sıra: sabit üstte, sonra en yeni; okunmamış sayısı', () {
      final List<EventAnnouncement> list = sortAnnouncementFeed(<EventAnnouncement>[
        const EventAnnouncement(id: 'a', publishedAtMs: 10),
        const EventAnnouncement(id: 'b', publishedAtMs: 30),
        const EventAnnouncement(id: 'c', publishedAtMs: 5, pinned: true),
      ]);
      expect(list.map((EventAnnouncement a) => a.id), <String>['c', 'b', 'a']);
      expect(announcementUnreadCount(list, 9), 2);
    });

    test('parçalı tepki sayacı web ile aynı (eksi görünmez)', () {
      final Map<String, int> c = mergeReactionCounts(<String, Object?>{'like': 2, 'heart': 1}, <Map<String, Object?>>[
        <String, Object?>{'like': 3},
        <String, Object?>{'heart': -5, 'party': 1},
      ]);
      expect(c['like'], 5);
      expect(c['heart'], 0);
      expect(c['party'], 1);
      expect(c.length, 8);
    });

    test('belge çözümleme, program satırı, bağlantılar, hata anahtarı, 90 gün', () {
      final EventAnnouncement a = EventAnnouncement.fromMap('x', <String, dynamic>{
        'kind': 'schedule',
        'status': 'published',
        'schedule': <String, dynamic>{
          'before': <String, dynamic>{'date': '2026-12-15', 'time': '10:00', 'place': 'A Salonu'},
          'after': <String, dynamic>{'date': '2026-12-15', 'time': '11:00', 'place': 'B Salonu'},
        },
        'file': <String, dynamic>{'size': 1600000},
      });
      expect(a.before!.line, '15.12.2026 · 10:00 · A Salonu');
      expect(a.after!.line, '15.12.2026 · 11:00 · B Salonu');
      expect(a.fileSizeText, '1.5 MB');
      expect(announcementLinks('bak: https://regipass.com/x ve http://a.b').length, 2);
      expect(announcementErrorKey('not-registered'), 'ann.err.not-registered');
      expect(announcementErrorKey('??'), 'ann.err.generic');
      const int end = 1000000;
      expect(announcementCanReact(end, end + 1000), isTrue);
      expect(announcementCanReact(end, end + 3 * 3600 * 1000 + kAnnouncementReadOnlyAfterMs + 1), isFalse);
    });
  });

  group('katalog damgası', () {
    test('planFeatures planTier\'dan önce gelir', () {
      expect(planFeatureAllowed('starter', 'reportFile'), isFalse);
      expect(planFeatureAllowed('starter', 'reportFile', <String, bool>{'reportFile': true}), isTrue);
      expect(planFeatureAllowed('campus', 'halls', <String, bool>{'halls': false}), isFalse);
      expect(planFeatureAllowed('', 'photos'), isTrue);
      expect(planFormLimits(null, planFeatures: <String, bool>{'sessions': false}).allowSessions, isFalse);
    });

    test('etkinlik belgesinden planFeatures ve audience okunur', () {
      final AppEvent e = AppEvent.fromMap('e1', <String, dynamic>{
        'title': 'x',
        'planTier': 'starter',
        'planFeatures': <String, dynamic>{'messages': true, 'bad': 'x'},
        'audience': <String, dynamic>{'v': 1, 'studentsOnly': true},
      });
      expect(e.planFeatures, <String, bool>{'messages': true});
      expect(e.audience!['studentsOnly'], true);
    });
  });

  group('profil durumu', () {
    test('eski profil: öğrenci; Mezun sınıfı → mezun; atlayan → diğer', () {
      expect(resolveProfileStatus(<String, dynamic>{}), 'student');
      expect(resolveProfileStatus(<String, dynamic>{'classYear': 'Mezun'}), 'graduate');
      expect(resolveProfileStatus(<String, dynamic>{'status': 'skipped'}), 'other');
      expect(isAlumniLike(<String, dynamic>{'status': 'employee', 'educationLevel': 'bachelor', 'university': 'X'}), isTrue);
      expect(isAlumniLike(<String, dynamic>{'status': 'employee', 'educationLevel': 'high_school'}), isFalse);
    });

    test('duruma göre alanlar web ile aynı', () {
      expect(visibleFieldsFor('student'), <String>['city', 'university', 'department', 'studentNumber', 'classYear']);
      expect(visibleFieldsFor('employee', 'high_school'), <String>['city', 'educationLevel', 'employer', 'sector']);
      expect(requiredFieldsFor('graduate'), <String>['city', 'university', 'department', 'educationLevel']);
      expect(visibleFieldsFor('skipped'), isEmpty);
    });

    test('kayıt yükü: atla, mezun, hatalar', () {
      final StatusPayload skip = buildStatusPayload('skipped', const <String, Object?>{});
      expect(skip.ok, isTrue);
      expect(skip.values['graduationYear'], isNull);
      expect(skip.values['studentNumber'], '');
      final StatusPayload grad = buildStatusPayload('graduate', <String, Object?>{
        'city': 'İstanbul', 'university': 'U', 'department': 'D', 'educationLevel': 'bachelor', 'graduationYear': '2022', 'studentNumber': '123',
      }, nowYear: 2026);
      expect(grad.ok, isTrue);
      expect(grad.values['classYear'], 'Mezun');
      expect(grad.values['graduationYear'], 2022);
      expect(grad.values['studentNumber'], '');
      expect(buildStatusPayload('', const <String, Object?>{}).errorKey, 'prf.err.status');
      expect(buildStatusPayload('graduate', <String, Object?>{'city': 'a', 'university': 'b', 'department': 'c', 'educationLevel': 'high_school'}).errorKey, 'prf.err.educationLevel');
      expect(buildStatusPayload('graduate', <String, Object?>{'city': 'a', 'university': 'b', 'department': 'c', 'educationLevel': 'master', 'graduationYear': '1900'}).errorKey, 'prf.err.graduationYear');
      expect(buildStatusPayload('academic', <String, Object?>{'city': 'a', 'university': 'b'}).errorKey, 'prf.err.unit');
    });

    test('Keşfet kartı türü', () {
      const int now = 1000;
      expect(profilePromptKind(<String, dynamic>{'status': 'student'}, enabled: false, nowMs: now), isNull);
      expect(profilePromptKind(<String, dynamic>{'statusSource': 'migration', 'status': 'graduate'}, enabled: true, nowMs: now), 'migrated');
      expect(profilePromptKind(<String, dynamic>{}, enabled: true, nowMs: now), 'education');
      expect(profilePromptKind(<String, dynamic>{'status': 'graduate'}, enabled: true, nowMs: now), isNull);
      expect(profilePromptKind(<String, dynamic>{'status': 'student'}, enabled: true, nowMs: now, eduVerify: false), isNull);
      expect(profilePromptKind(<String, dynamic>{'status': 'student'}, enabled: true, nowMs: now), 'education');
      expect(profilePromptKind(<String, dynamic>{}, enabled: true, nowMs: now, snoozedUntilMs: now + 1), isNull);
    });

    test('okul e-postası: doğrulanmış sayılma, uyuşmazlık, hata metni', () {
      final Map<String, dynamic> p = <String, dynamic>{
        'status': 'student', 'university': 'İstanbul Teknik Üniversitesi', 'eduVerifiedUntilMs': 5000, 'eduDomain': 'itu.edu.tr', 'eduUniversity': 'Istanbul Teknik Universitesi',
      };
      expect(isEduVerified(p, 1000), isTrue);
      expect(isEduVerified(p, 6000), isFalse);
      expect(isEduVerified(<String, dynamic>{...p, 'status': 'graduate'}, 1000), isFalse);
      expect(eduUniversityMismatch(<String, dynamic>{...p, 'university': 'Boğaziçi Üniversitesi'}, 1000), isTrue);
      expect(isValidEduEmail('ad.soyad@ogr.itu.edu.tr'), isTrue);
      expect(isValidEduEmail('olmaz'), isFalse);
      expect(eduErrorText('edu-domain-mismatch', <String, Object?>{'expected': <String>['itu.edu.tr']}).params['domains'], '@itu.edu.tr');
      expect(eduErrorText('edu-code-wrong', <String, Object?>{'attemptsLeft': 2}).params['left'], '2');
      expect(eduErrorText('?', const <String, Object?>{}, 'resource-exhausted').key, 'edu.err.rate');
    });

    test('doğum yılı ve 18+ beyanı', () {
      expect(latestBirthYear(2026), 2009);
      expect(birthYearOptions(2026).first, 2009);
      expect(birthYearOptions(2026).last, 1940);
      expect(parseBirthYear('2004', 2026), 2004);
      expect(parseBirthYear('2015', 2026), isNull);
      expect(needsBirthYear(<String, dynamic>{}, enabled: true), isTrue);
      expect(needsBirthYear(<String, dynamic>{'birthYear': 2003}, enabled: true), isFalse);
      expect(ageDeclRequest('x'), <String, Object?>{'ageOver18': true, 'ageVersion': 'kayit-yas-beyan-2026-10-26', 'source': 'register'});
    });

    test('hedef kitle reddi kayıtta "uygun değil" sayılır', () {
      for (final String r in <String>['status-required', 'students-only', 'alumni-only', 'edu-verify-required', 'edu-verified-only']) {
        expect(outcomeForReason(r), RegistrationOutcome.notEligible);
        expect(audienceErrorKey(r), isNotNull);
      }
    });
  });

  test('yeni metin anahtarlarının TR + EN karşılığı var', () {
    final List<String> files = <String>[
      'lib/features/student/announcements_card.dart',
      'lib/features/student/profile_prompt_cards.dart',
      'lib/features/onboarding/profile_status_fields.dart',
      'lib/domain/profile_status.dart',
      'lib/domain/announcements.dart',
    ];
    final RegExp re = RegExp(r"'((?:ann|edu|prf|sp1|form|studentInfo|registration)\.[A-Za-z0-9.-]+)'");
    final Set<String> keys = <String>{};
    for (final String f in files) {
      for (final RegExpMatch m in re.allMatches(File(f).readAsStringSync())) {
        if (!m.group(1)!.endsWith('.')) keys.add(m.group(1)!);
      }
    }
    for (final String s in <String>[...kProfileStatuses]) {
      keys.add('prf.status.$s');
    }
    for (final String s in kSectors) {
      keys.add('prf.sector.$s');
    }
    for (final String l in kEducationLevels) {
      keys.add('prf.edu.$l');
    }
    for (final ({String id, String emoji}) r in kAnnouncementReactions) {
      keys.add('ann.react.${r.id}');
    }
    for (final String r in <String>['status-required', 'students-only', 'alumni-only', 'edu-verify-required', 'edu-verified-only']) {
      keys.add('registration.errors.$r');
    }
    final List<String> missing = <String>[
      for (final String k in keys)
        for (final String lang in <String>['tr', 'en'])
          if (translate(k, language: lang) == k) '$lang:$k',
    ];
    expect(missing, isEmpty);
  });
}
