/// Profilde kayıtlı şehir / üniversite / bölüm değerlerini seçim listelerinin
/// kanonik yazımına çevirir.
///
/// Neden: düzenleme ekranında üniversite listesi `kCityUniversities[şehir]`
/// ile bulunur ve anahtar BİREBİR eşleşmek zorundadır. Eski web sürümlerinden,
/// yönetici düzeltmelerinden ya da içe aktarmadan gelen kayıtlarda şehir
/// "Istanbul", "istanbul", "İstanbul " gibi yazılmış olabiliyor; o hâlde liste
/// boş geliyor, üniversite alanına dokununca seçenek yerine "önce şehir seçin"
/// uyarısı çıkıyordu. Karşılaştırma `foldTr` ile yapılır (büyük/küçük harf,
/// Türkçe karakter, fazla boşluk farkı yok sayılır) — web'deki
/// `findCanonicalOption` ile aynı kural.
library;

import '../core/text_utils.dart';
import '../data/department_data.dart';
import '../data/location_data.dart';

/// [value] listede (katlanmış hâliyle) varsa kanonik yazımı, yoksa ''.
String canonicalOf(String? value, Iterable<String> options) {
  final String folded = foldTr(value);
  if (folded.isEmpty) return '';
  for (final String option in options) {
    if (foldTr(option) == folded) return option;
  }
  return '';
}

/// Normalleştirilmiş konum/bölüm üçlüsü.
typedef ProfileLocation = ({String city, String university, String department});

/// Kayıtlı değerleri seçim listelerine oturtur.
///
/// - Şehir listede varsa kanonik yazımına çevrilir.
/// - Üniversite o şehrin listesinde aranır; bulunamazsa ve üniversite tek bir
///   şehirde geçiyorsa şehir de oradan düzeltilir (şehri hiç tutmayan eski
///   kayıtlar için).
/// - Bölüm [departments] listesinde aranır.
/// - Eşleşmeyen değer olduğu gibi (kırpılarak) bırakılır: kullanıcı ekranda
///   eski değerini görür ve listeden yeniden seçebilir; veri sessizce silinmez.
ProfileLocation normalizeProfileLocation({
  required String city,
  required String university,
  String department = '',
  Map<String, List<String>> cityUniversities = kCityUniversities,
  List<String> cities = kTurkeyCities,
  List<String> departments = kCommonDepartments,
}) {
  String outCity = canonicalOf(city, cities);
  String outUniversity = outCity.isEmpty
      ? ''
      : canonicalOf(university, cityUniversities[outCity] ?? const <String>[]);

  if (outUniversity.isEmpty && foldTr(university).isNotEmpty) {
    final List<MapEntry<String, String>> hits = <MapEntry<String, String>>[];
    for (final MapEntry<String, List<String>> entry
        in cityUniversities.entries) {
      final String hit = canonicalOf(university, entry.value);
      if (hit.isNotEmpty) hits.add(MapEntry<String, String>(entry.key, hit));
    }
    // Şehir tutuyorsa ama üniversite o şehirde değilse şehri değiştirme;
    // yalnızca şehir hiç tanınmıyorsa ve aday tekse düzelt.
    if (hits.length == 1 && outCity.isEmpty) {
      outCity = hits.first.key;
      outUniversity = hits.first.value;
    }
  }

  final String outDepartment = canonicalOf(department, departments);

  return (
    city: outCity.isNotEmpty ? outCity : city.trim(),
    university: outUniversity.isNotEmpty ? outUniversity : university.trim(),
    department: outDepartment.isNotEmpty ? outDepartment : department.trim(),
  );
}
