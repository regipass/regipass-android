/// İP-M2 (Mobil 2): profil durumu, hedef kitle, doğum yılı, okul e-postası ve 18+ beyanı — saf kurallar.
/// Web: js/modules/profile/profile-status.js, demographics.js, edu-domains.js (durum kısmı),
///      js/modules/auth/age-declaration-rules.js. Asıl denetim sunucuda.
///
/// Geriye uyum (web ile aynı):
///   • "status" alanı olmayan eski profil ÖĞRENCİ sayılır; sınıfı "Mezun" olan MEZUN.
///   • "Şimdilik atla" (status: "skipped"): yalnız herkese açık etkinliklere kaydolur.
///   • Yeni hedef kitle kuralları yalnız profileStatus anahtarı açıkken ve etkinlikte audience varken.
library;

const List<String> kProfileStatuses = <String>['student', 'graduate', 'employee', 'academic', 'other'];
const String kSkippedStatus = 'skipped';
const List<String> kEducationLevels = <String>['high_school', 'associate', 'bachelor', 'master', 'doctorate'];
const List<String> kDegreeLevels = <String>['associate', 'bachelor', 'master', 'doctorate'];
const List<String> kSectors = <String>['technology', 'education', 'health', 'finance', 'public', 'industry', 'trade', 'media', 'law', 'ngo', 'other'];
const String kGraduateClassYear = 'Mezun';
const int kMinGraduationYear = 1950;
const int kProfileTextMax = 100;
const List<String> kEduStatuses = <String>['student', 'academic'];

const List<String> _allFields = <String>[
  'city', 'university', 'department', 'studentNumber', 'classYear',
  'educationLevel', 'graduationYear', 'employer', 'sector', 'unit',
];
const List<String> _optionalFields = <String>['graduationYear', 'employer', 'sector'];

String _text(Object? v) => (v ?? '').toString().replaceAll(RegExp(r'\s+'), ' ').trim();

bool isGraduateClassYear(Object? v) {
  final String s = _text(v).toLowerCase();
  return s == 'mezun' || s == 'graduate';
}

bool isStatusSkipped(Map<String, dynamic>? p) => p != null && p['status'] == kSkippedStatus;

/// Profilin durumu (alan yoksa eski kurala göre; atlayan "diğer").
String resolveProfileStatus(Map<String, dynamic>? p) {
  final Object? s = p?['status'];
  if (s is String && kProfileStatuses.contains(s)) return s;
  if (s == kSkippedStatus) return 'other';
  return isGraduateClassYear(p?['classYear']) ? 'graduate' : 'student';
}

/// Hedef kitlede mezun sayılır mı (mezun + üniversite bitirmiş çalışan).
bool isAlumniLike(Map<String, dynamic>? p) {
  final String s = resolveProfileStatus(p);
  if (s == 'graduate') return true;
  return s == 'employee' && kDegreeLevels.contains(p?['educationLevel']) && _text(p?['university']).isNotEmpty;
}

/// Duruma göre formda görünen alanlar.
List<String> visibleFieldsFor(String status, [String educationLevel = '']) => switch (status) {
      'graduate' => <String>['city', 'university', 'department', 'educationLevel', 'graduationYear'],
      'employee' => kDegreeLevels.contains(educationLevel)
          ? <String>['city', 'educationLevel', 'university', 'department', 'employer', 'sector']
          : <String>['city', 'educationLevel', 'employer', 'sector'],
      'academic' => <String>['city', 'university', 'unit'],
      'other' => <String>['city'],
      kSkippedStatus => const <String>[],
      _ => <String>['city', 'university', 'department', 'studentNumber', 'classYear'],
    };

List<String> requiredFieldsFor(String status, [String educationLevel = '']) =>
    visibleFieldsFor(status, educationLevel).where((String f) => !_optionalFields.contains(f)).toList();

List<String> educationLevelsFor(String status) => switch (status) {
      'graduate' => kDegreeLevels,
      'employee' => kEducationLevels,
      _ => const <String>[],
    };

/// Kayıt / düzenleme sonucu: yazılacak alanlar ya da ilk hata.
class StatusPayload {
  const StatusPayload.ok(this.values)
      : ok = true,
        field = '',
        code = '';
  const StatusPayload.fail(this.field, this.code)
      : ok = false,
        values = const <String, Object?>{};
  final bool ok;
  final Map<String, Object?> values;
  final String field;

  /// "required" | "invalid"
  final String code;

  /// Hata metni anahtarı (web statusErrorMessage).
  String get errorKey => switch (field) {
        'status' => 'prf.err.status',
        'educationLevel' => 'prf.err.educationLevel',
        'graduationYear' => 'prf.err.graduationYear',
        'sector' => 'prf.err.sector',
        'unit' => 'prf.err.unit',
        _ => 'prf.err.required',
      };
}

/// Web buildStatusPayload ile aynı: duruma ait olmayan alanlar boşaltılır.
StatusPayload buildStatusPayload(String status, Map<String, Object?> raw, {int? nowYear}) {
  final int year = nowYear ?? DateTime.now().year;
  if (status == kSkippedStatus) {
    return StatusPayload.ok(<String, Object?>{
      'status': status,
      'statusSource': 'self',
      for (final String f in _allFields) f: f == 'graduationYear' ? null : '',
    });
  }
  if (!kProfileStatuses.contains(status)) return const StatusPayload.fail('status', 'required');
  final String level = _text(raw['educationLevel']);
  final List<String> visible = visibleFieldsFor(status, level);
  final List<String> required = requiredFieldsFor(status, level);
  final Map<String, Object?> values = <String, Object?>{'status': status, 'statusSource': 'self'};
  for (final String f in _allFields) {
    if (!visible.contains(f)) {
      values[f] = f == 'graduationYear' ? null : '';
      continue;
    }
    final String v = _text(raw[f]);
    if (required.contains(f) && v.isEmpty) return StatusPayload.fail(f, 'required');
    final int max = f == 'studentNumber' ? 30 : kProfileTextMax;
    values[f] = v.length > max ? v.substring(0, max) : v;
  }
  if (visible.contains('educationLevel') && !educationLevelsFor(status).contains(values['educationLevel'])) {
    return const StatusPayload.fail('educationLevel', 'invalid');
  }
  if (visible.contains('sector') && '${values['sector']}'.isNotEmpty && !kSectors.contains(values['sector'])) {
    return const StatusPayload.fail('sector', 'invalid');
  }
  if (visible.contains('graduationYear')) {
    final String r = _text(raw['graduationYear']);
    if (r.isEmpty) {
      values['graduationYear'] = null;
    } else {
      final int? y = int.tryParse(r);
      if (y == null || y < kMinGraduationYear || y > year) return const StatusPayload.fail('graduationYear', 'invalid');
      values['graduationYear'] = y;
    }
  }
  if (status == 'graduate') values['classYear'] = kGraduateClassYear;
  return StatusPayload.ok(values);
}

// ── Okul e-postası (durum) ────────────────────────────────────────────────

/// Türkçe duyarsız ad karşılaştırması (web foldName'in sade hâli).
String foldName(Object? v) {
  String s = (v ?? '').toString().replaceAll('I', 'i').replaceAll('İ', 'i').replaceAll('ı', 'i').toLowerCase();
  const Map<String, String> tr = <String, String>{'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a', 'î': 'i', 'û': 'u'};
  tr.forEach((String k, String r) => s = s.replaceAll(k, r));
  return s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

/// Doğrulanmış (ve süresi dolmamış) öğrenci / akademisyen mi?
/// Web'deki alan adı listesi mobilde yok: profildeki üniversite doğrulanan üniversiteyle
/// aynı değilse rozet gösterilmez (sunucu yine asıl kararı verir).
bool isEduVerified(Map<String, dynamic>? p, int nowMs) {
  if (p == null) return false;
  final String status = resolveProfileStatus(p);
  if (isStatusSkipped(p) || !kEduStatuses.contains(status)) return false;
  final num? until = p['eduVerifiedUntilMs'] as num?;
  if (until == null || until <= nowMs) return false;
  if (_text(p['eduDomain']).isEmpty) return false;
  final String uni = _text(p['university']);
  if (uni.isEmpty) return true;
  return foldName(p['eduUniversity']) == foldName(uni);
}

/// Doğrulama süresi var ama üniversite uyuşmuyor (Profilim'de uyarı).
bool eduUniversityMismatch(Map<String, dynamic>? p, int nowMs) {
  if (p == null) return false;
  final num? until = p['eduVerifiedUntilMs'] as num?;
  return until != null && until > nowMs && !isEduVerified(p, nowMs) && kEduStatuses.contains(resolveProfileStatus(p));
}

bool isValidEduEmail(String v) {
  final String e = v.trim().toLowerCase();
  return e.length <= 120 && RegExp(r'^[^\s@]+@([a-z0-9-]+(\.[a-z0-9-]+)+)$').hasMatch(e);
}

/// eduSendCode / eduVerifyCode ret nedeni → metin anahtarı (+ parametre).
({String key, Map<String, Object?> params}) eduErrorText(String reason, Map<String, Object?> details, [String code = '']) {
  switch (reason) {
    case 'edu-invalid-email':
      return (key: 'edu.err.invalid', params: const <String, Object?>{});
    case 'edu-not-school-email':
      return (key: 'edu.err.notSchool', params: const <String, Object?>{});
    case 'edu-domain-mismatch':
      final Object? exp = details['expected'];
      final String list = exp is List ? exp.map((Object? d) => '@$d').join(', ') : '';
      return list.isEmpty
          ? (key: 'edu.err.mismatch', params: const <String, Object?>{})
          : (key: 'edu.err.mismatchExpected', params: <String, Object?>{'domains': list});
    case 'edu-email-taken':
      return (key: 'edu.err.taken', params: const <String, Object?>{});
    case 'edu-too-many-sends':
      return (key: 'edu.err.tooManySends', params: const <String, Object?>{});
    case 'edu-code-wrong':
      return (key: 'edu.err.wrong', params: <String, Object?>{'left': '${details['attemptsLeft'] ?? ''}'});
    case 'edu-too-many-attempts':
      return (key: 'edu.err.tooManyAttempts', params: const <String, Object?>{});
    case 'edu-code-expired':
      return (key: 'edu.err.expired', params: const <String, Object?>{});
    case 'edu-no-code':
      return (key: 'edu.err.noCode', params: const <String, Object?>{});
    case 'edu-code-format':
      return (key: 'edu.err.format', params: const <String, Object?>{});
    case 'edu-off':
      return (key: 'edu.err.off', params: const <String, Object?>{});
    case 'rate-limited':
      return (key: 'edu.err.rate', params: const <String, Object?>{});
    default:
      return (key: code == 'resource-exhausted' ? 'edu.err.rate' : 'edu.err.generic', params: const <String, Object?>{});
  }
}

// ── Keşfet kartları ─────────────────────────────────────────────────────

bool needsStatusPrompt(Map<String, dynamic>? p, {required bool enabled}) {
  if (!enabled || p == null) return false;
  if (p['statusPromptDismissed'] == true) return false;
  return !kProfileStatuses.contains(p['status']) || p['statusSource'] == 'migration';
}

bool needsEducationPrompt(Map<String, dynamic>? p, {required bool enabled, required int nowMs, bool eduVerify = true}) {
  if (!enabled || p == null) return false;
  if (isStatusSkipped(p)) return true;
  if (!eduVerify) return false;
  if (!kEduStatuses.contains(resolveProfileStatus(p))) return false;
  return !isEduVerified(p, nowMs);
}

/// Keşfet'in üstündeki TEK kart: "migrated" | "education" | null (web profilePromptKind).
String? profilePromptKind(Map<String, dynamic>? p, {required bool enabled, required int nowMs, int snoozedUntilMs = 0, bool eduVerify = true}) {
  if (!enabled || p == null) return null;
  if (snoozedUntilMs > nowMs) return null;
  if (p['statusSource'] == 'migration' && p['statusPromptDismissed'] != true) return 'migrated';
  if (needsStatusPrompt(p, enabled: enabled) || needsEducationPrompt(p, enabled: enabled, nowMs: nowMs, eduVerify: eduVerify)) return 'education';
  return null;
}

/// Kayıt reddi → metin anahtarı (prf / edu). Değilse null.
String? audienceErrorKey(String reason) => switch (reason) {
      'status-required' => 'prf.alert.statusRequired',
      'students-only' => 'prf.alert.studentsOnly',
      'alumni-only' => 'prf.alert.alumniOnly',
      'edu-verify-required' => 'edu.alert.verifyRequired',
      'edu-verified-only' => 'edu.alert.verifiedOnly',
      _ => null,
    };

// ── Doğum yılı (İP-SP1) ─────────────────────────────────────────────────
const int kMinAge = 17;
const int kOldestBirthYear = 1940;
const int kBirthYearSnoozeMs = 7 * 24 * 3600 * 1000;

int latestBirthYear([int? nowYear]) => (nowYear ?? DateTime.now().year) - kMinAge;

List<int> birthYearOptions([int? nowYear]) => <int>[
      for (int y = latestBirthYear(nowYear); y >= kOldestBirthYear; y--) y,
    ];

int? parseBirthYear(Object? v, [int? nowYear]) {
  final String s = (v ?? '').toString().trim();
  if (!RegExp(r'^\d{4}$').hasMatch(s)) return null;
  final int y = int.parse(s);
  return y >= kOldestBirthYear && y <= latestBirthYear(nowYear) ? y : null;
}

bool needsBirthYear(Map<String, dynamic>? p, {required bool enabled}) =>
    enabled && p != null && parseBirthYear(p['birthYear']) == null;

// ── 18+ beyanı (İP-KRR3) ────────────────────────────────────────────────
const String kAgeDeclVersion = 'kayit-yas-beyan-2026-10-26';
const List<String> kAgeDeclSources = <String>['register', 'info', 'club-info'];

Map<String, Object?> ageDeclRequest(String source) => <String, Object?>{
      'ageOver18': true,
      'ageVersion': kAgeDeclVersion,
      'source': kAgeDeclSources.contains(source) ? source : 'register',
    };
