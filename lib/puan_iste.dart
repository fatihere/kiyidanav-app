import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1.24.0: Mera raporunu üçüncü kez okuyan üyeye mağazanın kendi puan penceresini açar.
///
/// Mağaza kuralları: herkese aynı biçimde sorulur; önce "beğendin mi?" diye eleme yapılmaz, karşılığında kupon verilmez.
/// Pencerenin gerçekten görünüp görünmeyeceğine Google Play / App Store karar verir ve uygulamaya sonucu bildirmez.
class PuanIste {
  static const esik = 3;
  /// Aynı oturumda rapora girip çıkmak ayrı okuma sayılmaz
  static const okumaArasi = Duration(minutes: 30);
  static const tekrarArasi = Duration(days: 120);

  static const _sayiKey = 'puan_rapor_sayisi';
  static const _okumaKey = 'puan_son_okuma';
  static const _sorulduKey = 'puan_son_soru';

  /// Testlerde değiştirilir. Pencere istenebildiyse true döner.
  @visibleForTesting
  static Future<bool> Function() magazaPenceresi = _magazaPenceresi;

  static Future<bool> _magazaPenceresi() async {
    final r = InAppReview.instance;
    if (!await r.isAvailable()) return false;
    await r.requestReview();
    return true;
  }

  /// Rapor ekranda yeterince kaldığında çağrılır. [sorulabilir] false ise (üstte başka sayfa var) yalnız sayılır.
  static Future<void> raporOkundu({bool Function()? sorulabilir, DateTime? simdi}) async {
    try {
      final now = simdi ?? DateTime.now();
      final p = await SharedPreferences.getInstance();
      final son = p.getInt(_okumaKey);
      if (son != null && _gecen(son, now) < okumaArasi) return;
      final sayi = (p.getInt(_sayiKey) ?? 0) + 1;
      await p.setInt(_okumaKey, now.millisecondsSinceEpoch);
      await p.setInt(_sayiKey, sayi);
      if (sayi < esik) return;
      final soruldu = p.getInt(_sorulduKey);
      if (soruldu != null && _gecen(soruldu, now) < tekrarArasi) return;
      if (sorulabilir != null && !sorulabilir()) return;
      if (await magazaPenceresi()) await p.setInt(_sorulduKey, now.millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('puan penceresi: $e'); // raporu hiçbir durumda etkilemesin
    }
  }

  /// Değerlendirme kartından mağazaya giden üyeye pencere [tekrarArasi] boyunca yeniden açılmaz.
  static Future<void> magazayaGidildi({DateTime? simdi}) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_sorulduKey, (simdi ?? DateTime.now()).millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Telefonun saati geri alınmışsa süre dolmuş sayılmaz
  static Duration _gecen(int ms, DateTime now) => Duration(milliseconds: (now.millisecondsSinceEpoch - ms).abs());
}
