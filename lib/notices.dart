import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:workmanager/workmanager.dart';
import 'package:app_settings/app_settings.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'av_gunu.dart' show AvGunleri;
import 'badi.dart';
import 'etkinlik.dart';
import 'fk_bildirim.dart';
import 'bait_card.dart';
import 'config.dart';
import 'hava_uyari.dart';
import 'main.dart';
import 'kiyidabiri.dart' show KampanyaHatirlatici;
import 'kurallar.dart';
import 'mera_widget.dart';
import 'models.dart';
import 'overlays.dart';
import 'screens/category_screen.dart';
import 'screens/product_screen.dart';
import 'sea.dart';
import 'solunar.dart';
import 'theme.dart';
import 'updates.dart';
import 'web_page_screen.dart';

/// Tüm uygulamadan sayfa açabilmek için (bildirime dokununca)
final navKey = GlobalKey<NavigatorState>();

/// Yönetim panelinden gönderilen bildirim / kampanya
class Notice {
  final String id;
  final String type; // rapor | urun | kategori | kampanya
  final String title;
  final String body;
  final String image;
  final String target; // ürün/kategori no veya web adresi
  final String date;

  const Notice(
      {required this.id,
      required this.type,
      required this.title,
      required this.body,
      this.image = '',
      this.target = '',
      this.date = ''});

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
        id: '${j['id'] ?? ''}',
        type: '${j['tip'] ?? 'kampanya'}',
        title: '${j['baslik'] ?? ''}',
        body: '${j['metin'] ?? ''}',
        image: '${j['gorsel'] ?? ''}',
        target: '${j['hedef'] ?? ''}',
        date: '${j['tarih'] ?? ''}',
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'tip': type, 'baslik': title, 'metin': body, 'gorsel': image, 'hedef': target, 'tarih': date};

  bool get hasImage => image.startsWith('https://');
}

class Notices {
  static const _seenKey = 'notice_seen';
  static const _notifiedKey = 'notice_notified';
  static const _taskName = 'kiyidanav-bildirim';

  static final plugin = FlutterLocalNotificationsPlugin();

  /// Sadece gerçek uygulamada (main) açılır; testlerde ağ/eklenti çağrısı yapılmaz
  static bool enabled = false;
  static final items = ValueNotifier<List<Notice>>(const []);
  static final unread = ValueNotifier<int>(0);

  /// Bildirim sesi: olta makinesi kalama sesi (res/raw/kalama.ogg, iki kez çalar).
  /// Android'de kanal sesi sonradan değiştirilemediği için yeni kanal açıldı; eski kanal silinir.
  static const channelId = 'kiyidanav_kalama';
  static const _oldChannelId = 'kiyidanav_duyuru';

  /// 1.13.0: kalama sesinin süresi panelden 1–10 sn seçilir. Android'de kanal sesi sonradan
  /// değişmediği için her süre ayrı kanaldır (kiyidanav_kalama_N, res/raw/kalama_N.ogg).
  static int kalamaSure = 10;
  static String get kalamaKanal => 'kiyidanav_kalama_$kalamaSure';
  static RawResourceAndroidNotificationSound get _sound => RawResourceAndroidNotificationSound('kalama_$kalamaSure');
  static String get _iosSes => 'kalama_$kalamaSure.caf';

  /// KıyıdanPaylaş paylaşımları, mesajlar ve takip istekleri.
  /// 1.13.2: bunlar da olta makinesi kalama sesiyle çalar (kalama kanalını kullanır); eski
  /// "telefonun sesiyle" kanalı (kiyidanav_topluluk) kaldırılır.
  static const toplulukChannelId = 'kiyidanav_topluluk';
  static bool toplulukTipi(String t) => t == 'paylas' || t == 'mesaj' || t == 'takip' || t == 'etkilesim' || t == 'etkinlik' || t == 'etkinlik_grup';

  /// Panelde "Olta makinesi bildirim sesi" kapatılırsa telefonun standart sesiyle çalan kanal
  static const plainChannelId = 'kiyidanav_genel';

  /// Sunucudan gelir (bildirimler yanıtındaki "ses"); varsayılan kalama sesi
  static bool reelSound = true;

  static AndroidNotificationDetails get _channel => AndroidNotificationDetails(
        kalamaKanal,
        'Kampanyalar ve mera bilgisi',
        channelDescription: 'KıyıdanAv kampanya, ürün ve günlük mera balık bilgisi bildirimleri',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_notify',
        color: Tide.turuncu,
        sound: _sound,
        playSound: true,
      );

  /// Panelden gelen süreye göre kalama kanalını kurar; eski süre kanallarını kaldırır
  static Future<void> kalamaKanaliKur([int? sure]) async {
    if (sure != null) kalamaSure = sure.clamp(1, 10);
    final a = _android;
    if (a == null) return;
    try {
      await a.createNotificationChannel(AndroidNotificationChannel(
        kalamaKanal,
        'Kampanyalar ve mera bilgisi',
        description: 'KıyıdanAv kampanya, ürün ve günlük mera balık bilgisi bildirimleri (olta makinesi sesi)',
        importance: Importance.high,
        sound: _sound,
        playSound: true,
      ));
      for (var n = 1; n <= 10; n++) {
        if (n != kalamaSure) await a.deleteNotificationChannel(channelId: 'kiyidanav_kalama_$n');
      }
    } catch (e) {
      debugPrint('kalama kanalı: $e');
    }
  }

  // ---------------- Sunucu ----------------
  static Future<List<Notice>> fetch() async {
    final uri = Uri.parse(AppConfig.apiUrl).replace(queryParameters: {'a': 'bildirimler'});
    final res = await http.get(uri, headers: const {'Accept': 'application/json'}).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return const [];
    final j = jsonDecode(res.body);
    if (j is! Map || j['ok'] != true) return const [];
    reelSound = j['ses'] != false;
    final sure = j['ses_sure'];
    if (sure is num && sure.toInt().clamp(1, 10) != kalamaSure) await kalamaKanaliKur(sure.toInt());
    return ((j['items'] as List?) ?? [])
        .whereType<Map>()
        .map((e) => Notice.fromJson(Map<String, dynamic>.from(e)))
        .where((n) => n.id.isNotEmpty && n.title.isNotEmpty)
        .toList();
  }

  // ---------------- Başlatma ----------------
  static Future<void> initPlugin({bool foreground = false}) async {
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_notify'),
        // iPhone: izin, açılışta değil askPermission() ile istenir
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: foreground ? (r) => _openPayload(r.payload) : null,
    );
  }

  /// Uygulama açılışında: bildirim eklentisi, izin, arka plan görevi, açılışı bildirimle olduysa yönlendirme
  static Future<void> start() async {
    try {
      await initPlugin(foreground: true);
      // Firebase bildirimleri de bu kanalı kullanır; önceden oluşturulmalı
      await _android?.createNotificationChannel(const AndroidNotificationChannel(
        channelId,
        'Kampanyalar ve mera bilgisi (eski)',
        description: 'KıyıdanAv kampanya, ürün ve günlük mera balık bilgisi bildirimleri',
        importance: Importance.high,
        sound: RawResourceAndroidNotificationSound('kalama'),
        playSound: true,
      ));
      await kalamaKanaliKur();
      try {
        await _android?.deleteNotificationChannel(channelId: toplulukChannelId);
      } catch (_) {}
      await _android?.createNotificationChannel(const AndroidNotificationChannel(
        plainChannelId,
        'Kampanyalar ve mera bilgisi (standart ses)',
        description: 'KıyıdanAv bildirimleri, telefonun standart bildirim sesiyle',
        importance: Importance.high,
        playSound: true,
      ));
      try {
        await _android?.deleteNotificationChannel(channelId: _oldChannelId);
      } catch (_) {}
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final payload = launch?.notificationResponse?.payload;
        WidgetsBinding.instance.addPostFrameCallback((_) => _openPayload(payload));
      }
    } catch (e) {
      debugPrint('bildirim eklentisi: $e');
    }
    // iPhone'da düzenli arka plan kontrolü yok; bildirimler Firebase (APNs) ile gelir
    if (!Platform.isAndroid) return;
    try {
      await Workmanager().initialize(noticeDispatcher);
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        frequency: const Duration(minutes: 15), // Android'in izin verdiği en kısa aralık
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } catch (e) {
      debugPrint('arka plan görevi: $e');
    }
  }

  /// Android 13+ bildirim izni (ilk açılışta bir kez sorulur)
  static Future<void> askPermission() async {
    try {
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
    // Yedek yol: Firebase'in izin isteği (bazı üreticilerde sistem penceresini bu açar)
    if (await permissionEnabled() != true) {
      try {
        await FirebaseMessaging.instance.requestPermission();
      } catch (_) {}
    }
  }


  // ---------------- Uygulama içi ----------------
  /// Bildirimleri yeniler. Yeni kampanyalar pencere olarak açılmaz; üstteki kayan bantta görünür.
  static Future<void> refresh() async {
    if (!enabled) return;
    List<Notice> list;
    try {
      list = await fetch();
    } catch (_) {
      return;
    }
    final p = await SharedPreferences.getInstance();
    final seen = (p.getStringList(_seenKey) ?? const []).toSet();
    items.value = list;
    unread.value = list.where((n) => !seen.contains(n.id)).length;

    // Daha önce telefona düşmemiş yeni bildirimler: uygulama açıkken de göster
    final fresh = _fresh(list, p);
    await _markNotified(list, p);
    for (final n in fresh.take(3)) {
      try {
        await _show(n, p);
      } catch (e) {
        debugPrint('bildirim gösterilemedi: $e');
      }
    }
  }

  /// Telefona henüz düşmemiş ve son 2 gün içinde gönderilmiş bildirimler
  static List<Notice> _fresh(List<Notice> list, SharedPreferences p) {
    final notified = (p.getStringList(_notifiedKey) ?? const []).toSet();
    final limit = DateTime.now().subtract(const Duration(days: 2));
    return list.where((n) {
      if (notified.contains(n.id)) return false;
      final t = DateTime.tryParse(n.date);
      return t == null || t.isAfter(limit);
    }).toList();
  }

  /// Anlık bildirimle gelenleri "gösterildi" say (yedek kontrol tekrar göstermesin)
  static Future<void> markNotifiedIds(List<String> ids) async {
    final p = await SharedPreferences.getInstance();
    final notified = (p.getStringList(_notifiedKey) ?? const []).toSet()..addAll(ids);
    await p.setStringList(_notifiedKey, notified.take(200).toList());
  }

  /// Uygulama açıkken anlık bildirim geldi: telefona düşür, listeyi yenile
  static Future<void> showIncoming(Notice n) async {
    final p = await SharedPreferences.getInstance();
    final already = (p.getStringList(_notifiedKey) ?? const []).contains(n.id);
    await markNotifiedIds([n.id]);
    if (!already) {
      try {
        await _show(n, p);
      } catch (e) {
        debugPrint('bildirim gösterilemedi: $e');
      }
    }
    // Listeyi ve zil sayısını güncelle (sunucu önbelleği gecikebilir diye biraz bekle)
    Future<void>.delayed(const Duration(seconds: 3), () => refresh());
  }

  static Future<void> _markNotified(List<Notice> list, SharedPreferences p) async {
    final notified = (p.getStringList(_notifiedKey) ?? const []).toSet()..addAll(list.map((n) => n.id));
    await p.setStringList(_notifiedKey, notified.take(200).toList());
  }

  // ---------------- İzin ----------------
  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Bildirim izni açık mı? (bilinmiyorsa null)
  static Future<bool?> permissionEnabled() async {
    try {
      if (Platform.isIOS) {
        // iPhone: izin durumu Firebase üzerinden okunur
        final s = await FirebaseMessaging.instance.getNotificationSettings();
        return s.authorizationStatus == AuthorizationStatus.authorized ||
            s.authorizationStatus == AuthorizationStatus.provisional;
      }
      return await _android?.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  /// İzin iste; verilmezse telefonun bildirim ayarlarını açmayı önerir.
  /// İzin açıksa hemen bir deneme bildirimi gönderir.
  static Future<void> checkAndTest(BuildContext context) async {
    final ok = await ensurePermission(context, explain: false);
    if (!ok || !context.mounted) return;
    await plugin.show(
      id: 1,
      title: 'Bildirimler açık ✅',
      body: 'KıyıdanAv kampanya ve mera balık bilgisi bildirimlerini alacaksın.',
      notificationDetails: NotificationDetails(android: _channel, iOS: DarwinNotificationDetails(sound: _iosSes)),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Deneme bildirimi gönderildi. Bildirim çubuğuna bak.')));
    }
  }

  static const _askedAtKey = 'notice_perm_asked_at';

  /// Açılışta: izin kapalıysa (ilk kez veya 3 günde bir) açıklamalı izin iste
  static Future<void> askOnLaunch() async {
    if (!enabled) return;
    if (await permissionEnabled() == true) return;
    final p = await SharedPreferences.getInstance();
    final last = p.getInt(_askedAtKey) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last < const Duration(days: 3).inMilliseconds) return;
    await p.setInt(_askedAtKey, DateTime.now().millisecondsSinceEpoch);
    final ctx = navKey.currentState?.overlay?.context;
    if (ctx == null || !ctx.mounted) return;
    await ensurePermission(ctx, explain: true);
  }

  /// İzin akışı: (açıklama) → sistemin izin penceresi → olmazsa telefon ayarları
  static Future<bool> ensurePermission(BuildContext context, {required bool explain}) async {
    if (await permissionEnabled() == true) return true;
    if (explain && context.mounted) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AppDialog(
          closeResult: false,
          icon: const Icon(Icons.notifications_active, color: Tide.turuncu, size: 36),
          title: 'Kampanyaları kaçırma',
          content: const Text(
              'İndirimleri, yeni ürünleri ve günlük mera balık bilgisini bildirim olarak gönderelim mi?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Şimdi değil')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('İzin ver'),
            ),
          ],
        ),
      );
      if (yes != true) return false;
    }
    // 1) Sistemin izin penceresi
    await askPermission();
    if (await permissionEnabled() == true) return true;
    // 2) Pencere çıkmadıysa (Xiaomi vb. veya daha önce reddedildiyse): ayarlara yönlendir
    if (!context.mounted) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        closeResult: false,
        title: 'Bildirimler kapalı',
        content: const Text(
          'Telefonun ayarlarından açman gerekiyor. "Ayarları aç"a dokun, açılan ekranda '
          '"Bildirimleri göster" anahtarını aç ve geri dön.\n\n'
          'Xiaomi/Redmi/POCO: anahtar gri ise Ayarlar → Uygulamalar → İzinler → Bildirimler '
          'bölümünden KıyıdanAv\'ı aç.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ayarları aç'),
          ),
        ],
      ),
    );
    if (go == true) {
      try {
        await AppSettings.openAppSettings(type: AppSettingsType.notification);
      } catch (_) {
        await AppSettings.openAppSettings();
      }
    }
    return false;
  }

  static Future<void> markAllSeen() async {
    final p = await SharedPreferences.getInstance();
    final seen = (p.getStringList(_seenKey) ?? const []).toSet()..addAll(items.value.map((n) => n.id));
    await p.setStringList(_seenKey, seen.take(300).toList());
    unread.value = 0;
  }

  static Future<void> _openPayload(String? payload) async {
    if (payload == null || payload.isEmpty) return;
    try {
      open(Notice.fromJson(Map<String, dynamic>.from(jsonDecode(payload) as Map)));
    } catch (_) {}
  }

  /// Bildirimin hedefini açar
  static void open(Notice n) {
    final nav = navKey.currentState;
    switch (n.type) {
      case 'rapor':
      case 'rapor-kural':
        nav?.popUntil((r) => r.isFirst);
        shellTab.value = Shell.tabReport;
        break;
      case 'guncelleme':
        AppUpdate.start();
        break;
      case 'paylas': // 1.13.0: yeni KıyıdanPaylaş paylaşımı
        nav?.popUntil((r) => r.isFirst);
        shellTab.value = Shell.tabFishkrok;
        break;
      case 'mesaj': // 1.13.0: badi mesajı → sohbet
        final id = int.tryParse(n.target);
        if (id != null && id > 0) {
          final ad = n.title.replaceAll(' sana mesaj gönderdi', '').trim();
          nav?.push(MaterialPageRoute(builder: (_) => BadiSohbet(id: id, ad: ad.isEmpty ? 'Balıkçı' : ad)));
        } else {
          nav?.push(MaterialPageRoute(builder: (_) => const BadiKutu()));
        }
        break;
      case 'etkilesim': // 1.17.3: avına beğeni / yorum geldi → KıyıdanPaylaş bildirimleri
        nav?.push(MaterialPageRoute(builder: (_) => const FkBildirimEkrani()));
        break;
      case 'etkinlik': // 1.19.0: etkinliğe katılım, güncelleme, yeni etkinlik
      case 'etkinlik_grup': // 1.19.0: etkinlik grubunda yeni mesaj
        etkinlikBildirimiAc(nav, n.type, n.target);
        break;
      case 'takip': // 1.13.1: yeni takipçi → Beni takip edenler
        nav?.push(MaterialPageRoute(builder: (_) => const TakipEkrani(sekme: 1)));
        break;
      case 'siparis': // 1.14.1: sipariş durumu değişti → sipariş detayı uygulamanın içinde
        final no = Uri.tryParse(n.target)?.queryParameters['order_id'];
        nav?.push(MaterialPageRoute(
            builder: (_) => WebPageScreen(
                title: no == null ? 'Siparişlerim' : 'Sipariş #$no',
                route: no == null ? 'account/order' : 'account/order/info&order_id=$no')));
        break;
      case 'urun':
        final id = int.tryParse(n.target);
        if (id != null && id > 0) nav?.push(MaterialPageRoute(builder: (_) => ProductScreen(id: id)));
        break;
      case 'kategori':
        final id = int.tryParse(n.target);
        if (id != null && id > 0) {
          nav?.push(MaterialPageRoute(builder: (_) => CategoryScreen(category: Category(id: id, name: n.title))));
        }
        break;
      default:
        final u = Uri.tryParse(n.target);
        if (u != null && u.scheme == 'https') {
          if (u.host.endsWith(AppConfig.siteHost) && u.queryParameters['product_id'] != null) {
            final id = int.tryParse(u.queryParameters['product_id']!);
            if (id != null) {
              nav?.push(MaterialPageRoute(builder: (_) => ProductScreen(id: id)));
              return;
            }
          }
          launchUrl(u, mode: LaunchMode.externalApplication);
        } else if (n.target.isNotEmpty) {
          nav?.push(MaterialPageRoute(
              builder: (_) => SearchResultsScreen(query: n.target, title: n.title)));
        }
    }
  }

  // ---------------- Arka plan ----------------
  /// Uygulama kapalıyken yaklaşık 30 dakikada bir çalışır, yeni bildirimleri telefona düşürür
  static Future<void> backgroundCheck() async {
    final list = await fetch();
    final p = await SharedPreferences.getInstance();
    final fresh = _fresh(list, p);
    await _markNotified(list, p);
    if (fresh.isEmpty) return;
    await initPlugin();
    for (final n in fresh.take(3)) {
      await _show(n, p);
    }
    debugPrint('arka plan: ${fresh.length} bildirim');
  }

  /// Uygulamanın kendi ürettiği bildirim (ör. kullanıcının kuralı tuttu)
  static Future<void> yerelGoster(Notice n) async {
    await initPlugin();
    await _show(n, await SharedPreferences.getInstance());
  }

  /// Telefon bildirimini gösterir (görselliyse büyük resimli, uzunsa geniş metinli)
  static Future<void> _show(Notice n, SharedPreferences p) async {
    var body = n.body;
    if (n.type == 'rapor') body = await _reportLine(p) ?? body;
    StyleInformation? style;
    if (n.hasImage) {
      final bytes = await _image(n.image);
      if (bytes != null) {
        style = BigPictureStyleInformation(ByteArrayAndroidBitmap(bytes),
            contentTitle: n.title, summaryText: body.isEmpty ? null : body);
      }
    }
    if (style == null && body.length > 40) style = BigTextStyleInformation(body);
    final topluluk = toplulukTipi(n.type);
    // 1.13.2: KıyıdanPaylaş / mesaj / takip bildirimleri her zaman kalama sesiyle
    final details = topluluk
        ? AndroidNotificationDetails(
            kalamaKanal,
            _channel.channelName,
            channelDescription: _channel.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_stat_notify',
            color: Tide.turuncu,
            sound: _sound,
            playSound: true,
            styleInformation: style,
          )
        : (style == null && reelSound)
        ? _channel
        : AndroidNotificationDetails(
            reelSound ? _channel.channelId : plainChannelId,
            reelSound ? _channel.channelName : 'Kampanyalar ve mera bilgisi (standart ses)',
            channelDescription: _channel.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_stat_notify',
            color: Tide.turuncu,
            sound: reelSound ? _sound : null,
            playSound: true,
            styleInformation: style,
          );
    await plugin.show(
      id: n.id.hashCode & 0x7fffffff,
      title: n.title,
      body: body,
      notificationDetails: NotificationDetails(
          android: details, iOS: DarwinNotificationDetails(sound: (topluluk || reelSound) ? _iosSes : null)),
      payload: jsonEncode(n.toJson()),
    );
  }

  /// "Kartal: av verimliliği %72 (Verimli) — Uygun, biraz ağır takım tercih et"
  static Future<String?> _reportLine(SharedPreferences p) async {
    try {
      final name = p.getString('spot_v2');
      final spot = spotFromKey(name);
      final f = await SeaService.fetchWeek(spot);
      final score = FishingScore.compute(DateTime.now(),
          windKmh: f.now.effectiveWind,
          waveM: f.now.effectiveWave,
          pressureTrend: f.pressureTrend,
          rainMm: f.now.rainDay,
          currentKmh: f.now.currentKmh);
      return '${spot.name}: av verimliliği %$score (${FishingScore.label(score)}) — ${f.now.verdict}';
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _image(String url) async {
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (r.statusCode == 200 && r.bodyBytes.length < 1500000) return r.bodyBytes;
    } catch (_) {}
    return null;
  }
}

@pragma('vm:entry-point')
void noticeDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Notices.backgroundCheck();
    } catch (e) {
      debugPrint('arka plan hata: $e');
    }
    await MeraWidget.refreshIfStale(); // ana ekran kartı (saatte bir)
    await Kurallar.arkaPlanKontrol(); // kullanıcının kendi kuralları (1.12.0)
    await KampanyaHatirlatici.kontrol(); // 1.14.0: Kıyıdabiri kampanya hatırlatıcıları
    await AvGunleri.arkaPlanKontrol(); // 1.15.0: av günüm koşulları yeniden oluşuyor mu
    await HavaUyari.arkaPlanKontrol(); // 1.17.1: seçili merada hava değişimi uyarısı
    return true;
  });
}

/// 🔔 Bildirimler kutusu
class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  @override
  void initState() {
    super.initState();
    Notices.refresh().whenComplete(Notices.markAllSeen);
  }

  IconData _icon(String t) {
    switch (t) {
      case 'rapor':
        return Icons.set_meal;
      case 'urun':
        return Icons.phishing;
      case 'kategori':
        return Icons.category_outlined;
      case 'guncelleme':
        return Icons.system_update;
      default:
        return Icons.campaign_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirimler')),
      body: ValueListenableBuilder<List<Notice>>(
        valueListenable: Notices.items,
        builder: (_, list, __) => list.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Şu an yeni bir kampanya veya duyuru yok.', textAlign: TextAlign.center),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final n = list[i];
                  return Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Notices.open(n),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(
                          width: 92,
                          height: 92,
                          child: n.hasImage
                              ? Image.network(n.image,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(_icon(n.type), color: Tide.zeytin))
                              : Container(
                                  color: const Color(0xFFF1EFE6),
                                  child: Icon(_icon(n.type), color: Tide.zeytin, size: 32)),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(n.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              if (n.body.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(n.body,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, color: Color(0xFF55554A))),
                              ],
                              if (n.date.length >= 10) ...[
                                const SizedBox(height: 4),
                                Text(n.date.substring(0, 10),
                                    style: const TextStyle(fontSize: 11.5, color: Tide.misina)),
                              ],
                            ]),
                          ),
                        ),
                      ]),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Başlıktaki zil simgesi (okunmamış sayısıyla)
class NoticeBell extends StatelessWidget {
  const NoticeBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Notices.unread,
      builder: (_, n, __) => IconButton(
        tooltip: 'Bildirimler',
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NoticesScreen())),
        icon: Badge(
          isLabelVisible: n > 0,
          label: Text('$n'),
          backgroundColor: Tide.turuncu,
          child: const Icon(Icons.notifications_none, color: Tide.zeytinKoyu, size: 27),
        ),
      ),
    );
  }
}

/// Ana sayfadaki kampanya afişleri (görselli bildirimler)
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Notice>>(
      valueListenable: Notices.items,
      builder: (_, list, __) {
        final banners = list.where((n) => n.hasImage && n.type != 'rapor').take(6).toList();
        if (banners.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: SizedBox(
            height: 150,
            child: PageView.builder(
              controller: PageController(viewportFraction: 0.9),
              itemCount: banners.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Material(
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Notices.open(banners[i]),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.network(banners[i].image,
                          fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: Tide.zeytin)),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xAA000000)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 10,
                        child: Text(banners[i].title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
