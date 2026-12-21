import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'catches.dart';
import 'cevrimdisi.dart';
import 'config.dart';
import 'demo_data.dart';
import 'models.dart';
import 'moduller.dart';
import 'premium.dart';
import 'updates.dart';

/// Sunucu isteği reddetti (ör. "Ürün bulunamadı"). Mesaj kullanıcıya gösterilebilir.
class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}

/// Sunucuya ulaşılamadı veya API henüz yüklenmemiş.
class ApiUnavailable implements Exception {
  const ApiUnavailable();
  @override
  String toString() =>
      'Mağazaya bağlanılamadı. İnternet bağlantını kontrol edip tekrar dene.';
}

class Api {
  /// Örnek verilerle mi çalışıyoruz?
  static bool demo = false;

  static Future<Map<String, dynamic>> _get(Map<String, String> q, {String? uyeAnahtari}) async {
    final uri = Uri.parse(AppConfig.apiUrl).replace(queryParameters: q);
    if (uri.scheme != 'https') throw const ApiUnavailable(); // şifresiz bağlantı yok
    http.Response res;
    try {
      // Çevrimdışı mod: ayarlar her zaman, diğerleri modül açıksa son kayıttan
      res = await Cevrimdisi.get(uri,
          headers: {
            'Accept': 'application/json',
            'User-Agent': 'KiyidanAv-Android/1.0',
            // 1.16.0: üyeye özel ayarlar (ör. panelden üyeye göre ekran görüntüsü engeli)
            if (uyeAnahtari != null) 'X-Av-Anahtar': uyeAnahtari,
          },
          herZaman: q['a'] == 'config',
          // Mağaza listeleri (ana sayfa, ürünler) saklanmaz; yalnız mera raporuyla ilgili olanlar
          sakla: const {'config', 'dugumler', 'mera', 'bildirimler'}.contains(q['a']));
    } on TimeoutException {
      throw const ApiUnavailable();
    } on SocketException {
      throw const ApiUnavailable();
    } on http.ClientException {
      throw const ApiUnavailable();
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // HTML sayfa döndü → API dosyası henüz yok
      throw const ApiUnavailable();
    }
    if (j['ok'] != true) {
      throw ApiException(
          (j['error'] ?? 'İstek tamamlanamadı.').toString());
    }
    return j;
  }

  static Future<T> _withDemo<T>(
      Future<T> Function() real, T Function() fake) async {
    if (demo && AppConfig.demoFallback) return fake();
    try {
      final r = await real();
      demo = false;
      return r;
    } on ApiUnavailable {
      if (!AppConfig.demoFallback) rethrow;
      demo = true;
      return fake();
    }
  }

  /// Son yüklenen ayarlar (başarısız olursa varsayılanlar)
  static RemoteConfig config = const RemoteConfig();

  static Future<RemoteConfig> loadConfig() async {
    try {
      // Kurulu sürüm sunucuya bildirilir: yeni sürüm telefonlara ulaşınca herkese otomatik bildirim gider
      final uye = await CatchService.token();
      final j = await _get(uyeAnahtari: uye, {
        'a': 'config',
        if (AppUpdate.build.isNotEmpty) 'v': AppUpdate.build,
        if (AppUpdate.name.isNotEmpty) 'n': AppUpdate.name,
        'p': Platform.isIOS ? 'ios' : 'android',
      });
      config = RemoteConfig.fromJson(j);
      Moduller.yukle(j); // panel → Modüller
      Premium.yukle(j); // panel → Site ayarları → Ücretsiz / Premium
    } catch (_) {
      // Ayar alınamazsa varsayılanlarla devam
    }
    return config;
  }

  static Future<HomeData> home() => _withDemo(
      () async => HomeData.fromJson(await _get({'a': 'home'})),
      DemoData.home);

  static Future<List<Category>> categories(int parent) => _withDemo(
        () async {
          final j = await _get({'a': 'categories', 'parent': '$parent'});
          return ((j['items'] as List?) ?? [])
              .map((e) => Category.fromJson(e as Map<String, dynamic>))
              .toList();
        },
        () => DemoData.categories(parent),
      );

  /// [filtre]: marka, renk (virgülle numaralar), min, max (TL, KDV dahil), stok=1 — sitedeki kategori filtresinin aynısı
  static Future<PageResult> products(int category,
          {int page = 1, String sort = 'new', Map<String, String> filtre = const {}}) =>
      _withDemo(
        () async => PageResult.fromJson(await _get({
          'a': 'products',
          'category': '$category',
          'page': '$page',
          'sort': sort,
          ...filtre,
        })),
        () => DemoData.products(category: category, sort: sort),
      );

  /// [bait]: yem önerisinden gelen arama — sunucu tatlı su (alabalık vb.) ürünlerini eler.
  /// [category]: verilirse sonuçlar yalnızca o kategori ve alt kategorilerinden gelir.
  /// [filtre] ve [sort]: kategori ekranındakiyle aynı (marka, renk, min, max, stok) — 1.23.0 arama filtresi
  static Future<PageResult> search(String q,
          {int page = 1, bool bait = false, int category = 0, String? sort, Map<String, String> filtre = const {}}) =>
      _withDemo(
        () async => PageResult.fromJson(await _get({
              'a': 'search',
              'q': q,
              'page': '$page',
              if (bait) 'yem': '1',
              if (category > 0) 'category': '$category',
              if (sort != null) 'sort': sort,
              ...filtre,
            })),
        () => DemoData.search(q),
      );

  /// Kategorideki filtre seçenekleri (alt kategori, marka, renk, fiyat aralığı)
  static Future<KategoriFiltre> filtreler(int category) async =>
      KategoriFiltre.fromJson(await _get({'a': 'filtreler', 'category': '$category'}));

  /// Arama sonuçlarına göre filtre seçenekleri (kategori, marka, renk, fiyat aralığı) — 1.23.0
  static Future<KategoriFiltre> aramaFiltreleri(String q) async =>
      KategoriFiltre.fromJson(await _get({'a': 'filtreler', 'q': q}));

  static Future<ProductDetail> product(int id) => _withDemo(
      () async => ProductDetail.fromJson(
          await _get({'a': 'product', 'id': '$id'})),
      () => DemoData.product(id));
}
