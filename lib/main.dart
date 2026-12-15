import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import 'fk_bildirim.dart';
import 'acilis.dart';
import 'saatlik_skor.dart' show SkorAyar;
import 'api.dart';
import 'app_state.dart';
import 'catches.dart';
import 'ekran_koruma.dart';
import 'ekran_turu.dart';
import 'etkinlik_paylas.dart' show etkinlikLinkId, etkinlikLinkiAc;
import 'fishkrok.dart';
import 'hata.dart';
import 'kurallar.dart';
import 'profil.dart';
import 'locate.dart';
import 'av_gunu.dart' show AvGunleri;
import 'kiyidabiri.dart';
import 'meralarim.dart';
import 'mera.dart' show MemberGate;
import 'mera_oner.dart';
import 'mera_widget.dart';
import 'notices.dart';
import 'overlays.dart';
import 'premium.dart';
import 'push.dart';
import 'sea_card.dart';
import 'screens/account_screen.dart';
import 'screens/cart_screen.dart';
import 'screens/home_screen.dart';
import 'screens/report_screen.dart';
import 'screens/search_screen.dart';
import 'theme.dart';
import 'updates.dart';
import 'yonetici.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Hata.kur(); // açılamayan ekranlar boş kalmasın, nedeni yazsın
  await appState.load();
  await loadSelectedSpot();
  await Meralarim.yukle(); // 1.13.2: haritadan öğrenilen meralar
  unawaited(AvGunleri.yukle()); // 1.15.0: av günüm
  unawaited(MeraOnerApi.yukle()); // 1.14.0: onaylı topluluk meraları
  unawaited(SkorAyar.yukle()); // 1.17.0: av kayıtlarından öğrenilen skor düzeltmeleri
  await KiyidabiriAyar.yukle(); // 1.14.0: Kıyıdabiri robotu (görünürlük, ses, yer)
  await Locate.loadPref();
  await CampaignTicker.load();
  await AppUpdate.loadVersion();
  await CatchService.token(); // üye numarası (test modülleri için)
  // Yönetim panelindeki ayarlar (en fazla birkaç saniye beklenir)
  await Api.loadConfig().timeout(const Duration(seconds: 4), onTimeout: () => Api.config);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  Notices.enabled = !ekranTuru; // mağaza ekran görüntüsü derlemesinde izin pencereleri açılmasın
  Notices.kalamaSure = Api.config.kalamaSure; // panel → kalama sesi süresi
  await Kurallar.yukle();
  await Yonetici.yukle(); // 1.13.0: uygulamada yönetici girişi (ekran görüntüsü izni dahil)
  unawaited(EkranKoruma.uygula()); // panel → Ekran görüntüsü engeli
  runApp(const KiyidanAvApp());
  if (!ekranTuru) unawaited(Acilis.bildir()); // 1.17.2: panelde doğru aktif cihaz sayımı
  Premium.baslat(); // Play aboneliği + panelden verilen premium
  memberNotifier.addListener(Premium.vipYenile); // giriş / çıkışta panel hakkı yeniden sorulur
  if (!ekranTuru) Notices.start().whenComplete(Push.start);
  if (ekranTuru) unawaited(EkranTuru.baslat());
  // Android ana ekran kartı: panel ayarı ve üyeliğe göre hazırlanır
  MeraWidget.syncAccess(enabled: Api.config.features.homeWidget, member: appState.isMember);
  if (!ekranTuru && Api.config.features.location) Locate.silentUpdate(); // izin daha önce verildiyse en yakın merayı seç
}

class KiyidanAvApp extends StatefulWidget {
  const KiyidanAvApp({super.key});

  @override
  State<KiyidanAvApp> createState() => _KiyidanAvAppState();
}

class _KiyidanAvAppState extends State<KiyidanAvApp> with WidgetsBindingObserver {
  Timer? _poll;

  /// Uygulama ekrandayken bildirimler dakikada bir kontrol edilir
  void _startPoll() {
    _poll?.cancel();
    if (!Notices.enabled) return;
    _poll = Timer.periodic(const Duration(minutes: 1), (_) => Notices.refresh());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPoll();
    memberNotifier.addListener(_onMember);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Notices.enabled) _listenHomeWidget();
      if (Notices.enabled) _listenEtkinlikLink();
      await Notices.refresh();
      if (Notices.enabled) {
        await Future<void>.delayed(const Duration(seconds: 2));
        await AppUpdate.checkOnLaunch(); // Google Play'de yeni sürüm varsa "Güncelle"
        final ctx = navKey.currentContext;
        if (ctx != null && ctx.mounted) await ProfilFormu.ilkAcilis(ctx); // 1.12.0: yaş, kamış türü, il, ilçe
        await WelcomePopup.maybeShow(); // ilk girişte bir kez: Mera Bilgisi tanıtımı
        await Notices.askOnLaunch();
      }
    });
  }

  /// Üye girişi yapılınca (ilk kez) Mera Bilgisi tanıtımı
  void _onMember() {
    if (!Notices.enabled) return;
    MeraWidget.syncAccess(enabled: Api.config.features.homeWidget, member: memberNotifier.value);
    if (memberNotifier.value) {
      Future<void>.delayed(const Duration(milliseconds: 800), WelcomePopup.maybeShow);
      Future<void>.delayed(const Duration(seconds: 3), ProfilFormu.uyeyeBagla); // ilk açılış formu üyeliğe bağlansın
    }
  }

  /// 1.22.1: Etkinlik katılım linki (kiyidanav.com/etkinlik/?e=ID → kiyidanav://etkinlik/ID) uygulamayı etkinlikte açar
  StreamSubscription<Uri>? _linkSub;
  String _sonLink = '';
  DateTime _sonLinkZaman = DateTime(2000);
  void _listenEtkinlikLink() {
    void go(Uri? u) {
      final id = etkinlikLinkId(u);
      if (id == null) return;
      // Soğuk açılışta aynı link hem ilk link hem akış olarak gelebilir: bir kez aç
      final simdi = DateTime.now();
      if ('$u' == _sonLink && simdi.difference(_sonLinkZaman) < const Duration(seconds: 5)) return;
      _sonLink = '$u';
      _sonLinkZaman = simdi;
      etkinlikLinkiAc(navKey, id);
    }

    try {
      final al = AppLinks();
      al.getInitialLink().then(go, onError: (_) {});
      _linkSub = al.uriLinkStream.listen(go, onError: (_) {});
    } catch (_) {}
  }

  /// Ana ekran kartına dokunulunca Mera Bilgisi sekmesi açılır
  void _listenHomeWidget() {
    void go(Uri? u) {
      if (!MeraWidget.isWidgetLink(u)) return;
      navKey.currentState?.popUntil((r) => r.isFirst);
      shellTab.value = Shell.tabReport;
    }

    try {
      HomeWidget.initiallyLaunchedFromHomeWidget().then(go, onError: (_) {});
      HomeWidget.widgetClicked.listen(go, onError: (_) {});
    } catch (_) {}
  }

  @override
  void dispose() {
    memberNotifier.removeListener(_onMember);
    _linkSub?.cancel();
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!ekranTuru) Acilis.bildir(); // gün değiştiyse bir kez
      Notices.refresh();
      if (!ekranTuru) FkBildirim.yenile(); // 1.17.3: KıyıdanPaylaş zil rozeti
      _startPoll();
    } else if (state == AppLifecycleState.paused) {
      _poll?.cancel(); // arka planda WorkManager devralır
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KıyıdanAv',
      debugShowCheckedModeBanner: false,
      navigatorKey: navKey,
      scaffoldMessengerKey: Hata.mesajAnahtari,
      theme: Tide.theme(background: Api.config.ui.zemin, accent: Api.config.ui.vurgu),
      // iPhone'da ekran kaydı sürerken içerik gizlenir
      builder: (context, child) => EkranKorumaKatmani(child: child ?? const SizedBox.shrink()),
      home: const Shell(),
    );
  }
}

/// Seçili alt sekme (0: Keşfet, 1: Mera Bilgisi, 2: Fishkrok — panelde kapalıysa Ara, 3: Sepet, 4: Hesabım)
final shellTab = ValueNotifier<int>(0);

/// Ana sayfayı en üste kaydırıp yenilemek için sinyal
final homeReset = ValueNotifier<int>(0);

/// Açık tüm sayfaları kapatıp uygulamanın ana ekranına döner
void goHome() {
  navKey.currentState?.popUntil((r) => r.isFirst);
  shellTab.value = Shell.tabHome;
  homeReset.value++;
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  static const tabHome = 0, tabReport = 1, tabFishkrok = 2, tabCart = 3, tabAccount = 4;
  /// Fishkrok kapalıysa 2. sekme eskisi gibi "Ara"
  static const tabSearch = 2;

  /// Ürün araması: Fishkrok açıksa ayrı sayfa olarak, değilse "Ara" sekmesi
  static void openSearch(BuildContext context) {
    if (Api.config.features.fishkrok) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => Scaffold(appBar: AppBar(title: const Text('Ürün ara')), body: const SearchScreen())));
    } else {
      shellTab.value = tabSearch;
    }
  }

  /// Başka ekranlardan sekme değiştirmek için (kapanan ekranlardan da güvenli)
  static void goTo(BuildContext context, int index) => shellTab.value = index;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: shellTab,
      builder: (context, index, _) => _scaffold(index),
    );
  }

  Widget _scaffold(int index) {
    return Scaffold(
      // Yeni kampanya: üstte kayan bant (X ile kapatılır)
      body: TickerHost(
        // 1.14.0: Kıyıdabiri mini robotu (alt menünün üstünde, sürüklenebilir)
        child: KiyidabiriKatmani(child: IndexedStack(
          index: index,
          children: [
            const HomeScreen(),
            const ReportScreen(),
            // 1.20.0: KıyıdanPaylaş yalnız üyelere (üye olmayanda akış hiç yüklenmez)
            Api.config.features.fishkrok
                ? const MemberGate(
                    title: 'KıyıdanPaylaş üyelere özel',
                    message: 'Balıkçıların avlarını görmek, beğenmek, yorum yapmak ve kendi avını paylaşmak için ücretsiz üye ol.',
                    child: FishkrokEkrani())
                : const SearchScreen(),
            const CartScreen(),
            const AccountScreen(),
          ],
        )),
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: appState,
        // Telefonun büyük yazı ayarında etiketler iki satıra bölünüp simgeden kaymasın
        builder: (context, __) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: MediaQuery.of(context).textScaler.clamp(maxScaleFactor: 1.0)),
          // 1.21: canlı deniz zeminli, turuncu çerçeveli ve bölmeli alt menü; Mera Bilgisi hep kırmızı
          child: AltMenu(
            index: index,
            onSelect: (i) {
              if (i == Shell.tabHome) {
                goHome(); // her basışta ana ekran (en üst) gelir
              } else {
                shellTab.value = i;
              }
            },
            items: [
              const MenuOge(Icons.explore_outlined, Icons.explore, 'Keşfet'),
              const MenuOge(Icons.set_meal_outlined, Icons.set_meal, 'Mera Bilgisi', vurgu: true),
              if (Api.config.features.fishkrok)
                const MenuOge(null, null, 'Paylaş',
                    ozel: _FishkrokSekmeIkonu(secili: false), ozelSecili: _FishkrokSekmeIkonu(secili: true))
              else
                const MenuOge(Icons.search, Icons.search, 'Ara'),
              MenuOge(Icons.shopping_bag_outlined, Icons.shopping_bag, 'Sepet', rozet: appState.cartCount),
              const MenuOge(Icons.person_outline, Icons.person, 'Hesabım'),
            ],
          ),
        ),
      ),
    );
  }
}


class MenuOge {
  final IconData? ikon, seciliIkon;
  final String etiket;
  final bool vurgu;
  final int rozet;
  final Widget? ozel, ozelSecili;
  const MenuOge(this.ikon, this.seciliIkon, this.etiket,
      {this.vurgu = false, this.rozet = 0, this.ozel, this.ozelSecili});
}

/// Çerçeveli, bölmeli alt menü (site turuncusu çerçeve ve bölme çizgileri)
class AltMenu extends StatelessWidget {
  final int index;
  final ValueChanged<int> onSelect;
  final List<MenuOge> items;
  const AltMenu({super.key, required this.index, required this.onSelect, required this.items});

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) children.add(const VerticalDivider(width: 1.5, thickness: 1.5, color: Tide.turuncu));
      children.add(Expanded(child: _oge(items[i], i == index, () => onSelect(i))));
    }
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 6),
      child: Container(
        margin: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        height: 62,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Tide.menuUst, Tide.menuAlt]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Tide.turuncu, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }

  Widget _oge(MenuOge o, bool secili, VoidCallback onTap) {
    Widget ikon = secili
        ? (o.ozelSecili ?? Icon(o.seciliIkon, color: Colors.white, size: 24))
        : (o.ozel ?? Icon(o.ikon, color: Colors.white.withValues(alpha: 0.85), size: 24));
    if (o.rozet > 0) {
      ikon = Badge(label: Text('${o.rozet}'), backgroundColor: Tide.turuncu, child: ikon);
    }
    return Semantics(
      selected: secili,
      button: true,
      label: o.etiket,
      excludeSemantics: true,
      child: Material(
        color: o.vurgu ? (secili ? const Color(0xFFC81E23) : Tide.meraKirmizi) : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(
                color: secili ? Colors.white.withValues(alpha: 0.22) : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ikon,
            ),
            const SizedBox(height: 3),
            Text(o.etiket,
                maxLines: 1,
                overflow: TextOverflow.visible,
                softWrap: false,
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    letterSpacing: -0.2,
                    fontWeight: secili || o.vurgu ? FontWeight.w800 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _FishkrokSekmeIkonu extends StatelessWidget {
  final bool secili;
  const _FishkrokSekmeIkonu({required this.secili});
  @override
  Widget build(BuildContext context) => FishkrokLogo(boy: 24, kanca: secili ? fishkrokKoyu : const Color(0xFF5B5F55));
}
