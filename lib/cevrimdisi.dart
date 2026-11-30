import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catches.dart' show CatchService;
import 'moduller.dart';

/// Çevrimdışı mod (panel → Modüller → Çevrimdışı mod): başarılı yanıtlar telefonda saklanır; internet yokken
/// son kayıt gösterilir (en fazla panelde yazılan saat kadar eski). Kayalıkta çekmeyen yerde son rapor açılır.
class Cevrimdisi {
  static http.Client istemci = http.Client();

  /// Son gösterilen kaydın zamanı (null: canlı veri)
  static final ValueNotifier<DateTime?> kullanilan = ValueNotifier<DateTime?>(null);

  static const _dizin = 'cd_dizin_v1';
  static const _enCok = 40;

  static ModulCfg? get _modul => Moduller.app('cevrimdisi', uye: true);

  /// Modül açıksa saklanır/kullanılır; [herZaman]: ayar dosyası gibi modülden bağımsız saklananlar
  static bool _acik(bool herZaman) => herZaman || _modul != null;

  static Duration get gecerlilik => Duration(hours: (_modul?.n('saat', 12) ?? 12).round().clamp(1, 168).toInt());

  static String _anahtar(Uri u) => 'cd_${md5.convert(utf8.encode(u.toString())).toString()}';

  /// 1.20.0: mera, uydu, kesit, av ve topluluk verileri üyelere özel. kiyidanav.com isteklerine üyelik anahtarı
  /// (X-Av-Anahtar) eklenir; sunucu anahtarsız isteği reddedebilsin. Üye değilse başlık değişmez.
  static Future<Map<String, String>?> uyeBasligi(Uri u, [Map<String, String>? h]) async {
    if (!u.host.endsWith('kiyidanav.com') || (h?.containsKey('X-Av-Anahtar') ?? false)) return h;
    final t = await CatchService.token();
    if (t == null) return h;
    return {...?h, 'X-Av-Anahtar': t};
  }

  static Future<http.Response> get(Uri uri,
      {Map<String, String>? headers,
      Duration timeout = const Duration(seconds: 12),
      bool herZaman = false,
      bool sakla = true}) async {
    headers = await uyeBasligi(uri, headers);
    if (!sakla) return istemci.get(uri, headers: headers).timeout(timeout);
    // 1.19.0: aynı oturumda 10 dakika içinde aynı istek bellekten döner (meralar arasında gidip gelmek anında olur)
    final b = _bellekUygun(uri) ? _bellek[uri.toString()] : null;
    if (b != null && DateTime.now().difference(b.$2) < _bellekSure) {
      return http.Response.bytes(b.$1, 200, headers: const {'content-type': 'application/json; charset=utf-8'});
    }
    try {
      final r = await istemci.get(uri, headers: headers).timeout(timeout);
      if (r.statusCode == 200) {
        if (_bellekUygun(uri)) _bellege(uri, r.bodyBytes);
        if (_acik(herZaman)) {
          unawaited(_yaz(uri, r.bodyBytes));
          kullanilan.value = null;
        }
      }
      return r;
    } catch (e) {
      if (_acik(herZaman)) {
        final k = await oku(uri, herZaman: herZaman);
        if (k != null) {
          if (!herZaman) kullanilan.value = k.$2;
          return http.Response.bytes(k.$1, 200, headers: const {'content-type': 'application/json; charset=utf-8'});
        }
      }
      rethrow;
    }
  }

  // ---------------- 1.19.0: bellek + dosya önbelleği ----------------
  // Eskiden yanıtlar base64 olarak ayar dosyasına (SharedPreferences) yazılıyordu; 40 kayıt birkaç MB'a çıkıyor ve
  // Android her yazımda dosyanın tamamını baştan yazdığı için mera değişiminde takılma yapıyordu. Artık her yanıt
  // uygulama klasöründe ayrı bir dosyada durur; ayar dosyasında yalnız küçük dizin listesi kalır.
  static final Map<String, (List<int>, DateTime)> _bellek = {};
  static const _bellekSure = Duration(minutes: 10);
  static const _bellekEnCok = 60;
  static Directory? _klasor;
  static bool _tasindi = false;

  /// Yalnız hava/deniz tahmini, uydu, kıyı kesiti ve mera listesi bellekte tutulur (sepet, ayar vb. her zaman canlı)
  static bool _bellekUygun(Uri u) =>
      u.host.endsWith('open-meteo.com') ||
      u.path.endsWith('mobil-kesit.php') ||
      (u.path.endsWith('mobil-api.php') && const {'uydu', 'mera'}.contains(u.queryParameters['a']));

  static void _bellege(Uri uri, List<int> govde) {
    if (govde.length > 600000) return;
    _bellek.remove(uri.toString());
    _bellek[uri.toString()] = (govde, DateTime.now());
    while (_bellek.length > _bellekEnCok) {
      _bellek.remove(_bellek.keys.first);
    }
  }

  /// Testlerde ve "verileri yenile" durumunda
  static void bellegiTemizle() => _bellek.clear();

  /// Testlerde dosya klasörü (path_provider eklentisi olmadan)
  @visibleForTesting
  static set klasor(Directory d) => _klasor = d;

  static Future<Directory> _dizinAl() async {
    final k = _klasor;
    if (k != null) return k;
    final d = Directory('${(await getApplicationSupportDirectory()).path}/cevrimdisi');
    if (!await d.exists()) await d.create(recursive: true);
    return _klasor = d;
  }

  /// Eski sürümün ayar dosyasındaki büyük kayıtlarını bir kez siler (ayar dosyası küçülür, açılış hızlanır)
  static Future<void> _eskiyiTemizle(SharedPreferences p) async {
    if (_tasindi) return;
    _tasindi = true;
    if (p.getBool('cd_dosya_v2') == true) return;
    for (final k in p.getKeys().where((k) => k.startsWith('cd_') && k != _dizin).toList()) {
      await p.remove(k);
    }
    await p.remove(_dizin);
    await p.setBool('cd_dosya_v2', true);
  }

  static Future<void> _yaz(Uri uri, List<int> govde) async {
    if (govde.length > 400000) return;
    try {
      final p = await SharedPreferences.getInstance();
      await _eskiyiTemizle(p);
      final k = _anahtar(uri);
      final d = await _dizinAl();
      final zaman = DateTime.now().millisecondsSinceEpoch;
      await File('${d.path}/$k.bin').writeAsBytes([...utf8.encode('$zaman'), 10, ...govde], flush: false);
      final dizin = (p.getStringList('${_dizin}_d') ?? <String>[])..remove(k);
      dizin.insert(0, k);
      while (dizin.length > _enCok) {
        final eski = dizin.removeLast();
        try {
          await File('${d.path}/$eski.bin').delete();
        } catch (_) {}
      }
      await p.setStringList('${_dizin}_d', dizin);
    } catch (_) {}
  }

  /// Saklı yanıt ve zamanı (geçerlilik süresi dolduysa null)
  static Future<(List<int>, DateTime)?> oku(Uri uri, {bool herZaman = false}) async {
    try {
      final b = _bellek[uri.toString()];
      if (b != null && (herZaman || DateTime.now().difference(b.$2) <= gecerlilik)) return b;
      final f = File('${(await _dizinAl()).path}/${_anahtar(uri)}.bin');
      if (!await f.exists()) return null;
      final ham = await f.readAsBytes();
      final nl = ham.indexOf(10);
      if (nl < 1) return null;
      final t = DateTime.fromMillisecondsSinceEpoch(int.parse(utf8.decode(ham.sublist(0, nl))));
      if (!herZaman && DateTime.now().difference(t) > gecerlilik) return null;
      return (ham.sublist(nl + 1), t);
    } catch (_) {
      return null;
    }
  }
}
