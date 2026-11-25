/// İP-KA (Oturum 4): Keşfet okul bazlı + arama — saf kurallar.
///
/// Sunucu: functions/discoverIndex.js · Web: js/modules/events/discover-core.js
/// Normalize ve kelime kuralları üçünde AYNI olmalı (test: discover_search_test).
library;

const int discoverPageSize = 24;
const int searchMinLength = 2;
const int _maxPrefix = 15;

/// Türkçe karakterden bağımsız küçük harf ("Eczacılık" → "eczacilik").
String normalizeSearch(String? value) {
  String s = (value ?? '').replaceAll('I', 'i').replaceAll('ı', 'i');
  s = s.replaceAll('İ', 'i').toLowerCase();
  const Map<String, String> fold = <String, String>{
    'ç': 'c', 'ğ': 'g', 'ö': 'o', 'ş': 's', 'ü': 'u', 'â': 'a', 'î': 'i',
    'û': 'u', 'á': 'a', 'à': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ë': 'e',
    'ê': 'e', 'í': 'i', 'ì': 'i', 'ï': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o',
    'ú': 'u', 'ù': 'u', 'ñ': 'n', 'i̇': 'i',
  };
  fold.forEach((String k, String v) => s = s.replaceAll(k, v));
  // Birleşik vurgu işaretleri (NFD artığı) atılır.
  s = s.replaceAll(RegExp('[̀-ͯ]'), '');
  s = s.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Öğrencinin Keşfet anahtarları: herkese açık + bölüm koşullu + kendi okulu.
List<String> studentDiscoverKeys(String? university) {
  final List<String> keys = <String>['all', 'dept'];
  final String uni = normalizeSearch(university);
  if (uni.isNotEmpty) keys.add('u:$uni');
  return keys;
}

class SearchPlan {
  const SearchPlan(this.main, this.all);

  /// Sorguda kullanılan kelime (en uzun).
  final String main;

  /// İstemcide süzülen tüm kelimeler.
  final List<String> all;
}

SearchPlan? searchPlan(String? text) {
  final List<String> all = normalizeSearch(text)
      .split(' ')
      .map((String w) => w.length > _maxPrefix ? w.substring(0, _maxPrefix) : w)
      .where((String w) => w.length >= searchMinLength)
      .toList();
  if (all.isEmpty) return null;
  final List<String> byLen = <String>[...all]
    ..sort((String a, String b) => b.length.compareTo(a.length));
  return SearchPlan(byLen.first, all);
}

/// Kaydın arama kelimeleri aranan TÜM kelimeleri içeriyor mu?
bool matchesPlan(List<String> searchTokens, SearchPlan? plan) {
  if (plan == null) return true;
  final Set<String> tokens = searchTokens.toSet();
  return plan.all.every(tokens.contains);
}

/// "Daha fazla gör": sorgu sayfa + 1 ister; fazladan kayıt yoksa düğme çıkmaz.
class PageSlice<T> {
  const PageSlice(this.items, this.hasMore);
  final List<T> items;
  final bool hasMore;
}

PageSlice<T> splitPage<T>(List<T> docs, int pageLimit) => PageSlice<T>(
  docs.length > pageLimit ? docs.sublist(0, pageLimit) : docs,
  docs.length > pageLimit,
);

/// Kulüp dizini kaydı (club_directory).
class ClubSearchResult {
  const ClubSearchResult({
    required this.clubId,
    required this.clubName,
    this.university = '',
    this.logoUrl = '',
    this.searchTokens = const <String>[],
  });

  factory ClubSearchResult.fromMap(String id, Map<String, dynamic> m) =>
      ClubSearchResult(
        clubId: id,
        clubName: (m['clubName'] as String?) ?? '',
        university: (m['university'] as String?) ?? '',
        logoUrl: (m['logoUrl'] as String?) ?? '',
        searchTokens: ((m['searchTokens'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<String>()
            .toList(),
      );

  final String clubId;
  final String clubName;
  final String university;
  final String logoUrl;
  final List<String> searchTokens;
}

/// Önce öğrencinin kendi okulundaki kulüpler, sonra ada göre.
List<ClubSearchResult> sortClubResults(
  List<ClubSearchResult> clubs,
  String? studentUniversity,
) {
  final String uni = normalizeSearch(studentUniversity);
  int rank(ClubSearchResult c) =>
      uni.isNotEmpty && normalizeSearch(c.university) == uni ? 0 : 1;
  return <ClubSearchResult>[...clubs]..sort((ClubSearchResult a, ClubSearchResult b) {
    final int r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    return normalizeSearch(a.clubName).compareTo(normalizeSearch(b.clubName));
  });
}
