// İP-KA (Oturum 4): Keşfet arama kuralları — sunucu (functions/discoverIndex.js)
// ve web (js/modules/events/discover-core.js) ile aynı sonuçlar.
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/domain/discover_search.dart';
import 'package:regipass/data/university_handles.dart';
import 'package:regipass/domain/org_profile.dart'
    show organizerHandleBlock, slugifyHandle, titleScale;

void main() {
  test('normalizeSearch Türkçe karakterden bağımsız (sunucuyla aynı)', () {
    expect(
      normalizeSearch('Eczacılık Kulübü İSTİNYE'),
      'eczacilik kulubu istinye',
    );
    expect(normalizeSearch('  Çağ-Öğrenci  Şenliği! '), 'cag ogrenci senligi');
    expect(normalizeSearch(null), '');
  });

  test('öğrenci Keşfet anahtarları', () {
    expect(studentDiscoverKeys('İstinye Üniversitesi'), <String>[
      'all',
      'dept',
      'u:istinye universitesi',
    ]);
    expect(studentDiscoverKeys(''), <String>['all', 'dept']);
  });

  test('searchPlan en uzun kelimeyi sorgu kelimesi yapar', () {
    final SearchPlan? p = searchPlan('eczacilik gunu');
    expect(p?.main, 'eczacilik');
    expect(p?.all, <String>['eczacilik', 'gunu']);
    expect(searchPlan('a'), isNull);
    expect(searchPlan('   '), isNull);
  });

  test('eczacilik yazan Eczacılık\'ı bulur', () {
    // Sunucunun "Eczacılık Kariyer" için ürettiği kelime başlarından bir kısmı.
    const List<String> tokens = <String>[
      'ec',
      'ecz',
      'ecza',
      'eczac',
      'eczaci',
      'eczacil',
      'eczacili',
      'eczacilik',
      'ka',
      'kar',
      'kari',
      'kariy',
      'kariye',
      'kariyer',
    ];
    expect(matchesPlan(tokens, searchPlan('ECZACILIK')), isTrue);
    expect(matchesPlan(tokens, searchPlan('Eczacılık kar')), isTrue);
    expect(matchesPlan(tokens, searchPlan('eczacilik muzik')), isFalse);
  });

  test('Daha fazla gör: fazla kayıt yoksa düğme yok', () {
    expect(splitPage<int>(<int>[1, 2, 3], 3).hasMore, isFalse);
    final PageSlice<int> more = splitPage<int>(<int>[1, 2, 3, 4], 3);
    expect(more.hasMore, isTrue);
    expect(more.items, <int>[1, 2, 3]);
    expect(splitPage<int>(<int>[], 3).hasMore, isFalse);
  });

  test('kulüp sonuçlarında kendi okulu önce', () {
    final List<ClubSearchResult> out = sortClubResults(<ClubSearchResult>[
      const ClubSearchResult(
        clubId: '1',
        clubName: 'Zeka',
        university: 'İstinye',
      ),
      const ClubSearchResult(clubId: '2', clubName: 'Ada', university: 'Başka'),
      const ClubSearchResult(
        clubId: '3',
        clubName: 'Bal',
        university: 'istinye',
      ),
    ], 'İSTİNYE');
    expect(out.map((ClubSearchResult c) => c.clubName), <String>[
      'Bal',
      'Zeka',
      'Ada',
    ]);
  });

  test('İP-OP: uzun başlık küçülür (web ile aynı eşikler)', () {
    expect(titleScale('Kısa'), 1);
    expect(titleScale('a' * 45), 0.92);
    expect(titleScale('a' * 60), 0.85);
    expect(titleScale('a' * 120), 0.78);
  });

  test('İP-OP: kullanıcı adı yasakları web/sunucu ile aynı', () {
    String? b(String h) => organizerHandleBlock(h, kUniversityHandleCores);
    expect(b('istinye'), 'handle-university');
    expect(b('istinye-uni'), 'handle-university');
    expect(b('odtu'), 'handle-university');
    expect(b('ankara-universitesi'), 'handle-university');
    expect(b('regipass-x'), 'handle-reserved');
    expect(b('sks'), 'handle-reserved');
    expect(b('tekno'), isNull);
    expect(b('istinye-eczacilik'), isNull);
    expect(b('ab'), 'invalid-handle');
    expect(slugifyHandle('Eczacılık Kulübü'), 'eczacilik-kulubu');
  });
}
