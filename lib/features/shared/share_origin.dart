import 'dart:ui' show FlutterView, PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// iPad'de paylaşım penceresi (popover) için güvenli kaynak dikdörtgeni.
///
/// share_plus iPad'de `sharePositionOrigin` boşsa, sıfır boyutluysa ya da
/// ekranın dışına taşıyorsa paylaşımı HİÇ açmaz (hata döner). Düğmenin
/// konumu bazen ölçülemiyor (ağaçtan düşmüş bağlam, alttan açılan pencere
/// animasyonu, kaydırılmış liste). Bu yardımcı verilen dikdörtgeni ekranla
/// sınırlar; kullanılamıyorsa ekranın ortasında küçük bir nokta döndürür.
/// iPhone ve Android'de değer yok sayılır, zararsızdır.
Rect safeShareOrigin(Rect? origin) {
  final FlutterView? view =
      PlatformDispatcher.instance.implicitView ??
      PlatformDispatcher.instance.views.firstOrNull;
  if (view == null) return origin ?? const Rect.fromLTWH(0, 0, 1, 1);
  final Size size = view.physicalSize / view.devicePixelRatio;
  if (size.isEmpty) return origin ?? const Rect.fromLTWH(0, 0, 1, 1);
  final Rect screen = (Offset.zero & size).deflate(1);
  if (origin != null &&
      origin.isFinite &&
      origin.width > 0 &&
      origin.height > 0) {
    final Rect clipped = origin.intersect(screen);
    if (clipped.width >= 1 && clipped.height >= 1) return clipped;
  }
  return Rect.fromCenter(center: screen.center, width: 2, height: 2);
}

/// [context]'in ekrandaki dikdörtgeni (paylaşım balonu buradan çıkar).
///
/// `await`'ten ÖNCE çağrılmalı: indirme sürerken düğme ağaçtan düşebilir.
/// Ölçülemiyorsa `null` döner; [safeShareOrigin] o hâlde ekranın ortasını
/// kullanır.
Rect? shareOriginOf(BuildContext context) {
  if (!context.mounted) return null;
  final RenderObject? object = context.findRenderObject();
  if (object is! RenderBox || !object.hasSize || !object.attached) return null;
  return object.localToGlobal(Offset.zero) & object.size;
}

/// Cihazdaki bir dosyayı sistem paylaşım sayfasıyla açar.
///
/// "İndir"in mobil karşılığı budur: iPhone'da "Dosyalar'a Kaydet", AirDrop,
/// WhatsApp, Posta…; Android'de Drive/İndirilenler'e kaydet ve diğer
/// uygulamalar. iPad'de balon [origin]'den çıkar (bkz. [safeShareOrigin]).
Future<ShareResult> shareLocalFile(
  String path, {
  String? mimeType,
  String? subject,
  Rect? origin,
}) {
  return SharePlus.instance.share(
    ShareParams(
      files: <XFile>[XFile(path, mimeType: mimeType)],
      subject: subject,
      sharePositionOrigin: safeShareOrigin(origin),
    ),
  );
}
