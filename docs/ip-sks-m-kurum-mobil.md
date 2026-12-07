# İP-SKS-M — Kurum (SKS) paneli, mobil

Uygulamanın ikinci mağaza sürümüyle gelir. Web karşılığı `kurum.html`.

## Mobilde olanlar

| Sekme | İçerik | Sunucu çağrısı |
|---|---|---|
| Genel bakış | lisans durumu, bitiş tarihi, kulüp koltuğu, kulüp / etkinlik / kayıt / katılım sayıları, bekleyen onay şeridi | `institutionOverview` |
| Etkinlikler | onay bekleyen ve reddedilen etkinlikler; onayla / gerekçeyle reddet | `institutionReviewEvent` |
| Kulüpler | kulüp başvuruları; onay (kurum taahhüdü kutusuyla) / gerekçeyle ret; son kararlar | `instListClubApplications`, `instReviewClub` |
| Bildirimler | kişisel gelen kutusundaki `inst_*` ve `institution_*` bildirimleri | `users/{uid}/inbox` |

Raporlar, toplu kulüp ekleme, kampüs sayfası ve duyuru yazma **web'de kalır**: genel bakıştaki "Web'de aç" bağlantıları `kurum.html#raporlar|toplu|kampus|duyurular` adresini açar.

## Kim görür

- **Kişisel hesap** (öğrenci ya da organizatör): `myInstitutions` boş değilse Hesabım ekranının üstünde "Kurum paneli" kartı görünür → `/kurum`.
- **Kurum ekibinin yönetilen hesabı** (belirteçte `managed` + `institutionId`): giriş sonrası doğrudan `/kurum`; başka ekran açılmaz, sağ üstte çıkış.
- **Birim hesabı** (`unit`): eskisi gibi "web'de çalışır" notu.
- Birden çok kurum varsa üst çubuktaki değiştirme düğmesiyle seçilir.

Yetki ve aşama denetimi sunucudadır. Ekip anahtarı açıkken aşama özeti (`review`) gelir: sıra başka aşamadaysa ya da kulüp kurum formunu tamamlamadıysa düğmeler yerine açıklama görünür.

## Anahtar

Yeni anahtar yok. Kulüp başvuruları sekmesi web'deki `clubApproval` (kurum onayı) anahtarına bağlıdır; kapalıysa sekmede "bu kurum için açık değil" notu çıkar.

## Testler

- `test/sks_mobil_test.dart` (11): modeller, yönlendirme, gerekçesiz ret engeli, taahhüt kutusu, metin anahtarları.
- Ekran görüntüleri: `SHOTS_DIR=/tmp/sks flutter test --run-skipped -t design test/design --name sks`
