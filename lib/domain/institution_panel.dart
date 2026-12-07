/// İP-SKS-M (Mobil): kurum (SKS) paneli — saf modeller ve kurallar.
///
/// Sunucu karşılığı: functions/institutions.js (myInstitutions,
/// institutionOverview, institutionReviewEvent), institutionTeam.js
/// (ekip açıkken aşamalı onay, `review` özeti), institutionClubs.js
/// (instListClubApplications, instReviewClub). Web: kurum.html.
///
/// Mobilde: genel bakış + lisans, etkinlik onayları, kulüp başvuruları,
/// kuruma gelen bildirimler. Raporlar, toplu kulüp ekleme, kampüs sayfası
/// ve duyuru yazma web'de kalır ("Web'de aç").
library;

int _int(Object? v) => v is num ? v.toInt() : 0;
String _str(Object? v) => v is String ? v : '';
bool _bool(Object? v) => v == true;
Map<Object?, Object?> _map(Object? v) => v is Map ? v.cast<Object?, Object?>() : const <Object?, Object?>{};
List<Object?> _list(Object? v) => v is List ? v : const <Object?>[];

/// `myInstitutions` satırı.
class InstOption {
  const InstOption({required this.id, required this.name, this.university = '', this.active = true, this.role = ''});

  factory InstOption.fromMap(Map<Object?, Object?> m) => InstOption(
        id: _str(m['id']),
        name: _str(m['name']),
        university: _str(m['university']),
        active: m['active'] != false,
        role: _str(m['role']),
      );

  final String id;
  final String name;
  final String university;
  final bool active;
  final String role;
}

List<InstOption> parseInstitutions(Object? data) => _list(_map(data)['rows'])
    .map((Object? r) => InstOption.fromMap(_map(r)))
    .where((InstOption o) => o.id.isNotEmpty)
    .toList();

/// Ekip açıkken bekleyen etkinliğin aşama özeti (institutionTeam.reviewSummaries).
class InstReviewSummary {
  const InstReviewSummary({this.stage = 'sks', this.status = 'pending', this.formComplete = true, this.canDecide = true});

  factory InstReviewSummary.fromMap(Map<Object?, Object?> m) => InstReviewSummary(
        stage: _str(m['stage']).isEmpty ? 'sks' : _str(m['stage']),
        status: _str(m['status']).isEmpty ? 'pending' : _str(m['status']),
        formComplete: m['formComplete'] != false,
        canDecide: _bool(m['canDecide']),
      );

  final String stage;
  final String status;
  final bool formComplete;
  final bool canDecide;
}

class InstEvent {
  const InstEvent({
    required this.id,
    required this.title,
    this.clubName = '',
    this.dateMs = 0,
    this.approval = '',
    this.rejectReason = '',
    this.cancelled = false,
    this.quota = 0,
    this.eventFormat = 'in_person',
    this.registered = 0,
    this.checkedIn = 0,
    this.certificates = 0,
    this.review,
  });

  factory InstEvent.fromMap(Map<Object?, Object?> m) => InstEvent(
        id: _str(m['id']),
        title: _str(m['title']),
        clubName: _str(m['clubName']),
        dateMs: _int(m['eventDateAtMs']),
        approval: _str(m['institutionApproval']),
        rejectReason: _str(m['institutionRejectReason']),
        cancelled: _bool(m['cancelled']),
        quota: _int(m['quota']),
        eventFormat: _str(m['eventFormat']).isEmpty ? 'in_person' : _str(m['eventFormat']),
        registered: _int(m['registered']),
        checkedIn: _int(m['checkedIn']),
        certificates: _int(m['certificates']),
        review: m['review'] is Map ? InstReviewSummary.fromMap(_map(m['review'])) : null,
      );

  final String id;
  final String title;
  final String clubName;
  final int dateMs;
  final String approval;
  final String rejectReason;
  final bool cancelled;
  final int quota;
  final String eventFormat;
  final int registered;
  final int checkedIn;
  final int certificates;
  final InstReviewSummary? review;

  bool get isPending => !cancelled && (approval == 'pending' || approval == 'rejected');

  /// Karar düğmeleri açık mı? Ekip kapalıyken her bekleyen; açıkken sunucunun `canDecide`'ı.
  bool get canDecide => isPending && (review == null || review!.canDecide);

  /// Neden karar verilemiyor (metin anahtarı) — yoksa boş.
  String get blockedKey {
    final InstReviewSummary? r = review;
    if (r == null || r.canDecide) return '';
    if (!r.formComplete) return 'sks.ev.formMissing';
    if (r.status == 'rejected') return '';
    return 'sks.ev.otherStage';
  }
}

class InstLicense {
  const InstLicense({this.maxClubs = 0, this.seatsUsed, this.extraCapacity = 0});

  factory InstLicense.fromMap(Map<Object?, Object?> m) =>
      InstLicense(maxClubs: _int(m['maxClubs']), seatsUsed: m['seatsUsed'] is num ? _int(m['seatsUsed']) : null, extraCapacity: _int(m['extraCapacity']));

  final int maxClubs;
  final int? seatsUsed;
  final int extraCapacity;

  /// Koltuk doluluk oranı (0..1); bilinmiyorsa null.
  double? get usage => (seatsUsed == null || maxClubs <= 0) ? null : (seatsUsed! / maxClubs).clamp(0, 1).toDouble();
  bool get full => seatsUsed != null && maxClubs > 0 && seatsUsed! >= maxClubs;
}

class InstOverview {
  const InstOverview({
    required this.name,
    this.university = '',
    this.approvalRequired = false,
    this.endsAtMs = 0,
    this.active = true,
    this.license,
    this.clubs = 0,
    this.activeClubs = 0,
    this.events = const <InstEvent>[],
    this.role = '',
    this.can = const <String>[],
  });

  factory InstOverview.fromMap(Object? data) {
    final Map<Object?, Object?> d = _map(data);
    final Map<Object?, Object?> inst = _map(d['institution']);
    final List<Map<Object?, Object?>> clubs = _list(d['clubs']).map(_map).toList();
    final Map<Object?, Object?> team = _map(d['team']);
    return InstOverview(
      name: _str(inst['name']),
      university: _str(inst['university']),
      approvalRequired: _bool(inst['approvalRequired']),
      endsAtMs: _int(inst['endsAtMs']),
      active: inst['active'] != false,
      license: inst['license'] is Map ? InstLicense.fromMap(_map(inst['license'])) : null,
      clubs: clubs.length,
      activeClubs: clubs.where((Map<Object?, Object?> c) => _int(c['events']) > 0).length,
      events: _list(d['events']).map((Object? e) => InstEvent.fromMap(_map(e))).where((InstEvent e) => e.id.isNotEmpty).toList(),
      role: _str(team['role']),
      can: _list(team['can']).whereType<String>().toList(),
    );
  }

  final String name;
  final String university;
  final bool approvalRequired;
  final int endsAtMs;
  final bool active;
  final InstLicense? license;
  final int clubs;
  final int activeClubs;
  final List<InstEvent> events;
  final String role;
  final List<String> can;

  List<InstEvent> get liveEvents => events.where((InstEvent e) => !e.cancelled).toList();
  int get registered => liveEvents.fold(0, (int s, InstEvent e) => s + e.registered);
  int get checkedIn => liveEvents.fold(0, (int s, InstEvent e) => s + e.checkedIn);
  int get certificates => liveEvents.fold(0, (int s, InstEvent e) => s + e.certificates);

  /// Katılım oranı (yüzde, tam sayı); kayıt yoksa null.
  int? get rate => registered <= 0 ? null : ((checkedIn * 100) / registered).round();

  /// Onay bekleyenler: önce bekleyen, sonra reddedilen; tarihe göre yakın olan üstte.
  List<InstEvent> get pending {
    final List<InstEvent> out = events.where((InstEvent e) => e.isPending).toList();
    out.sort((InstEvent a, InstEvent b) {
      final int s = (a.approval == 'rejected' ? 1 : 0).compareTo(b.approval == 'rejected' ? 1 : 0);
      return s != 0 ? s : a.dateMs.compareTo(b.dateMs);
    });
    return out;
  }

  /// Lisans bitişine kalan gün (geçmişse negatif); bitiş yoksa null.
  int? daysLeft(int nowMs) => endsAtMs <= 0 ? null : ((endsAtMs - nowMs) / 86400000).floor();
}

class ClubApplication {
  const ClubApplication({
    required this.id,
    required this.clubName,
    this.canReview = false,
    this.fields = const <String>[],
    this.faculty = '',
    this.presidentName = '',
    this.emailMasked = '',
    this.purpose = '',
    this.submittedAtMs = 0,
    this.approval = '',
    this.rejectReason = '',
    this.reviewedAtMs = 0,
    this.documents = 0,
  });

  factory ClubApplication.fromMap(Map<Object?, Object?> m) => ClubApplication(
        id: _str(m['id']),
        clubName: _str(m['clubName']),
        canReview: _bool(m['canReview']),
        fields: _list(m['clubFields']).whereType<String>().toList(),
        faculty: _str(m['faculty']),
        presidentName: _str(m['presidentName']).trim(),
        emailMasked: _str(m['emailMasked']),
        purpose: _str(m['purpose']),
        submittedAtMs: _int(m['submittedAtMs']),
        approval: _str(m['institutionApproval']),
        rejectReason: _str(m['institutionRejectReason']),
        reviewedAtMs: _int(m['institutionReviewedAtMs']),
        documents: _list(m['documents']).length,
      );

  final String id;
  final String clubName;
  final bool canReview;
  final List<String> fields;
  final String faculty;
  final String presidentName;
  final String emailMasked;
  final String purpose;
  final int submittedAtMs;
  final String approval;
  final String rejectReason;
  final int reviewedAtMs;
  final int documents;
}

/// Kulüp onayında gösterilen taahhüt metni (instAccess.publicTerms).
class InstTerms {
  const InstTerms({this.version = '', this.draft = false, this.text = const <String, String>{}});

  factory InstTerms.fromMap(Map<Object?, Object?> m) {
    final Map<Object?, Object?> t = _map(m['text']);
    return InstTerms(
      version: _str(m['version']),
      draft: _bool(m['draft']),
      text: <String, String>{for (final MapEntry<Object?, Object?> e in t.entries) if (e.key is String && e.value is String) e.key! as String: e.value! as String},
    );
  }

  final String version;
  final bool draft;
  final Map<String, String> text;

  String textIn(String lang) => text[lang == 'en' ? 'en' : 'tr'] ?? text['tr'] ?? text['en'] ?? '';
}

class ClubApplications {
  const ClubApplications({this.pending = const <ClubApplication>[], this.decided = const <ClubApplication>[], this.terms = const InstTerms(), this.viewOnly = false});

  factory ClubApplications.fromMap(Object? data) {
    final Map<Object?, Object?> d = _map(data);
    List<ClubApplication> rows(Object? v) => _list(v).map((Object? r) => ClubApplication.fromMap(_map(r))).where((ClubApplication a) => a.id.isNotEmpty).toList();
    return ClubApplications(pending: rows(d['pending']), decided: rows(d['decided']), terms: InstTerms.fromMap(_map(d['terms'])), viewOnly: _bool(d['viewOnly']));
  }

  final List<ClubApplication> pending;
  final List<ClubApplication> decided;
  final InstTerms terms;
  final bool viewOnly;
}

/// Kuruma ait bildirim türleri (users/{uid}/inbox → kind).
bool isInstitutionInboxKind(String kind) => kind.startsWith('inst_') || kind.startsWith('institution_');

/// Sunucu ret nedeni → metin anahtarı.
String instErrorKey(String reason) => switch (reason) {
      'reason-required' => 'inst.reasonRequired',
      'terms-required' => 'sks.err.terms',
      'not-pending' => 'sks.err.notPending',
      'not-allowed' || 'not-manager' || 'permission-denied' => 'sks.err.notAllowed',
      'institution-inactive' => 'sks.err.inactive',
      'feature-off' || 'inst-team-off' => 'sks.err.featureOff',
      'form-incomplete' => 'sks.ev.formMissing',
      'event-cancelled' => 'sks.err.cancelled',
      'club-banned' => 'sks.err.notAllowed',
      'unavailable' || 'deadline-exceeded' => 'sks.err.offline',
      _ => 'inst.error',
    };

/// Web'de kalan bölümler (kurum.html sekmeleri).
const Map<String, String> kInstWebSections = <String, String>{
  'reports': 'raporlar',
  'bulk': 'toplu',
  'campus': 'kampus',
  'announcements': 'duyurular',
};

String instWebUrl(String site, [String section = '']) {
  final String hash = section.isEmpty ? '' : '#${kInstWebSections[section] ?? section}';
  return '$site/kurum.html$hash';
}
