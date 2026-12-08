# İP-M3 (Mobil 3) — web'deki yeni paketlerin uygulama karşılıkları

İkinci mağaza sürümüne girer. Hepsi web'deki anahtarlara bağlı; anahtar kapalıyken uygulama eskisi gibi davranır.

| Özellik | Anahtar | Uygulamada |
|---|---|---|
| Özel kayıt formu (İP-FORM) | `customForms` | "Kaydol"dan önce tam ekran form: 13 soru türü, koşullu soru, dolu seçenek pasif, aydınlatma, başvuru modu ("Başvurun alındı"). Dosya sorusu mobilde yok: zorunlu dosya varsa "regipass.com'dan tamamla"; isteğe bağlıysa not. |
| Bekleme listesinde ayrılmış yer (İP-BL) | `waitlistHold` | Etkinlik penceresinde "Yerin Ayrıldı — Kaydol (n dk)". |
| Kaydol-sil sınırı (İP-KS) | `cancelLimit` | 3. kayıtta uyarı penceresi; 3. silmede "24 saat kaydolamazsın"; beklemedeyken ne zaman açılacağı yazılır. |
| Kapıda telefonla bilet arama (İP-KOL) | `linkEasy` | Elle girişte bilet kodu ya da telefon. Cihazdaki listede telefon tutulmaz, yalnız son 10 hanenin özeti (web ile aynı FNV-1a). |
| Yoklama 2. aşama (İP-Y2) | `attendanceStrict` | Kapıda kodsuz eski bilet kabul edilmez. |
| Fiş okutma (İP-FS) | — | Görevli ekranında "Fiş okut": tür seç, bilet QR'ı ya da kodu; sonuç, kalan hak, son kullanım. İnternetsiz fiş okutma web'de kalır. |
| App Check | konsol | Kod zaten vardı (Play Integrity / DeviceCheck). Kalan: Arda'nın Firebase konsolunda iki uygulamayı App Check'e kaydetmesi. |

Çeviriler: `ff.*` anahtarları web'den `tool/convert_feature_i18n.mjs` ile (önek eklendi); diğerleri `extra_translations.dart`.

Testler: `test/m3_mobil3_test.dart` (11). Ekran görüntüleri: `m3-*` (design).
