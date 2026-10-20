/// Profildeki `gender` alanının olası değerleri (web ile aynı dizeler).
///
/// `unspecified` = "Belirtmek istemiyorum": kullanıcı bilinçli olarak
/// belirtmemeyi seçti. Boş dize ise hiç seçim yapılmamış (eski kayıt) demektir
/// ve kaydetmeden önce seçim istenir.
library;

abstract final class Gender {
  static const String male = 'male';
  static const String female = 'female';
  static const String unspecified = 'unspecified';

  static const List<String> values = <String>[male, female, unspecified];
}

/// Kayıtlı değeri seçicinin anladığı değere çevirir; tanınmayan/boş → ''.
String normalizeGender(String? value) {
  final String v = (value ?? '').trim().toLowerCase();
  return Gender.values.contains(v) ? v : '';
}
