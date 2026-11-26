/// İP-OP (Oturum 4b): organizatör profili — saf kurallar ve model.
///
/// Web: js/modules/clubs/org-profile-core.js (renk ve kurallar aynı).
/// Sunucu: functions/discoverIndex.js (club_directory), organizerStats.js.
library;

/// club_directory/{clubId}: yalnız herkese açık bilgi + toplam sayılar.
class OrgDirectory {
  const OrgDirectory({
    required this.clubId,
    required this.clubName,
    this.university = '',
    this.logoUrl = '',
    this.handle = '',
    this.bio = '',
    this.instagram = '',
    this.organizerType = 'club',
    this.followerCount = 0,
    this.eventCount = 0,
    this.attendanceCount = 0,
  });

  factory OrgDirectory.fromMap(String id, Map<String, dynamic> m) {
    int n(Object? v) => v is num ? v.toInt().clamp(0, 1 << 31) : 0;
    String s(Object? v) => v is String ? v : '';
    return OrgDirectory(
      clubId: id,
      clubName: s(m['clubName']),
      university: s(m['university']),
      logoUrl: s(m['logoUrl']),
      handle: s(m['handle']),
      bio: s(m['bio']),
      instagram: s(m['instagram']),
      organizerType: m['organizerType'] == 'company' ? 'company' : 'club',
      followerCount: n(m['followerCount']),
      eventCount: n(m['eventCount']),
      attendanceCount: n(m['attendanceCount']),
    );
  }

  final String clubId;
  final String clubName;
  final String university;
  final String logoUrl;
  final String handle;
  final String bio;
  final String instagram;
  final String organizerType;
  final int followerCount;
  final int eventCount;
  final int attendanceCount;
}

/// Afişsiz etkinlik için organizatöre SABİT otomatik kapak rengi (web ile aynı).
const List<int> autoCoverColors = <int>[
  0xFFB3262A,
  0xFF1F4E79,
  0xFF2E6B4F,
  0xFF6A3D9A,
  0xFF8A4B00,
  0xFF3A3436,
  0xFF0E6B6B,
  0xFF7A2E5A,
];

int autoCoverColor(String seed) {
  int h = 0;
  for (final int c in seed.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return autoCoverColors[h % autoCoverColors.length];
}

/// Paylaşılan profil bağlantısı: @kısa ad varsa /o/<ad>.
String orgProfileUrl(
  OrgDirectory org, {
  String origin = 'https://regipass.com',
}) => org.handle.isNotEmpty
    ? '$origin/o/${Uri.encodeComponent(org.handle)}'
    : '$origin/organizator.html?id=${Uri.encodeComponent(org.clubId)}';

/// Instagram bağlantısı (dizinde yalnız kullanıcı adı).
String instagramUrl(String name) =>
    RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(name)
    ? 'https://instagram.com/$name'
    : '';

/// Profilde gösterilecek etkinlik mi? (gizli, onay bekleyen, yalnız linkle: hayır)
bool profileShowsEvent(Map<String, dynamic> e) {
  if (e['hiddenGlobally'] == true || e['visibility'] == 'link') return false;
  const Set<String> blocked = <String>{'pending', 'rejected'};
  if (blocked.contains(e['approvalStatus'])) return false;
  if (blocked.contains(e['institutionApproval'])) return false;
  return true;
}

/// 3140 → "3.140" (tr) / "3,140" (en).
String formatCount(int n, {String lang = 'tr'}) {
  final String raw = (n < 0 ? 0 : n).toString();
  final String sep = lang == 'en' ? ',' : '.';
  final StringBuffer b = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) b.write(sep);
    b.write(raw[i]);
  }
  return b.toString();
}

/// Kart başlığı her zaman TAMAMI görünür (kesilmez); uzadıkça yazı küçülür.
/// Web: js/modules/clubs/org-profile-core.js#titleScale (aynı eşikler).
double titleScale(String title) {
  final int n = title.trim().length;
  if (n <= 32) return 1;
  if (n <= 50) return 0.92;
  if (n <= 75) return 0.85;
  return 0.78;
}

// ── Kullanıcı adı (web: js/modules/staff/managed-rules.js, sunucu: managedStaff.js) ──

final RegExp _orgRe = RegExp(r'^[a-z0-9](?:[a-z0-9-]{1,18})[a-z0-9]$');
const Set<String> _reserved = <String>{
  'admin',
  'yonetim',
  'yonetici',
  'regipass',
  'destek',
  'support',
  'root',
  'sistem',
  'system',
  'test',
  'demo',
  'gorevli',
  'kurum',
  'api',
  'www',
  'mail',
  'info',
  'help',
  'yardim',
};
const Set<String> _organizerReserved = <String>{
  'resmi',
  'official',
  'sks',
  'rektorluk',
  'dekanlik',
  'ogrenciisleri',
  'yok',
  'meb',
  'tubitak',
  'universite',
  'university',
  'kampus',
  'regipassresmi',
  'moderator',
};

/// Türkçe karakterleri sadeleştirir; küçük harf / rakam / tire bırakır (en çok 20).
String slugifyHandle(String raw, {int max = 20}) {
  const Map<String, String> tr = <String, String>{
    'ç': 'c',
    'ğ': 'g',
    'ı': 'i',
    'ö': 'o',
    'ş': 's',
    'ü': 'u',
    'â': 'a',
    'î': 'i',
    'û': 'u',
  };
  String s = raw.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();
  s = s.split('').map((String c) => tr[c] ?? c).join();
  s = s
      .replaceAll(RegExp(r'[\s_.]+'), '-')
      .replaceAll(RegExp(r'[^a-z0-9-]'), '')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  if (s.length > max) s = s.substring(0, max);
  return s.replaceAll(RegExp(r'-$'), '');
}

bool validOrgHandle(String h) =>
    _orgRe.hasMatch(h) && !h.contains('--') && !_reserved.contains(h);

/// null = uygun; yoksa "invalid-handle" | "handle-reserved" | "handle-university".
String? organizerHandleBlock(String h, Set<String> cores) {
  if (!validOrgHandle(h)) {
    return _reserved.contains(h) ? 'handle-reserved' : 'invalid-handle';
  }
  final String flat = h.replaceAll('-', '');
  if (_organizerReserved.contains(flat) || flat.startsWith('regipass')) {
    return 'handle-reserved';
  }
  if (RegExp('universite|university|unvrst').hasMatch(flat)) {
    return 'handle-university';
  }
  final String stripped = flat.replaceAll(RegExp(r'(uni|univ|unv)$'), '');
  if (cores.contains(flat) ||
      (stripped.length >= 3 && cores.contains(stripped))) {
    return 'handle-university';
  }
  return null;
}
