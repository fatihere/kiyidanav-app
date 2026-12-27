import 'dart:async';

import 'package:flutter/material.dart';

import 'config.dart';
import 'format.dart';
import 'main.dart' show Shell, shellTab;
import 'models.dart';
import 'parilti.dart';
import 'screens/category_screen.dart';
import 'screens/product_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// 1.25.0: Keşfet'in en üstündeki renkli, kendiliğinden kayan ürün vitrini ve renkli kategori kutuları.
/// Bütün ürün, fiyat ve indirimler mağazadan gelir; indirim rozeti yalnız gerçek indirimde çıkar.

/// Canlı renk çiftleri (sırayla kullanılır)
const vitrinRenkleri = [
  [Color(0xFFFF5A1F), Color(0xFFFFA62B)], // turuncu
  [Color(0xFF0077B6), Color(0xFF00B4D8)], // deniz mavisi
  [Color(0xFFD81159), Color(0xFFFF5C7A)], // mercan
  [Color(0xFF00897B), Color(0xFF26C6A2)], // turkuaz
  [Color(0xFF5B2EBF), Color(0xFF9D5CFF)], // mor
  [Color(0xFF2E8B3D), Color(0xFF8BC34A)], // yosun
];

class VitrinSlaytVeri {
  final HomeSection bolum;
  final ProductCard urun;
  const VitrinSlaytVeri(this.bolum, this.urun);
}

/// Her bölümden stokta olan ve resmi bulunan bir ürün; her gün sıradaki ürüne geçer.
List<VitrinSlaytVeri> vitrinSec(List<HomeSection> bolumler, DateTime gun) {
  final g = DateTime.utc(gun.year, gun.month, gun.day).difference(DateTime.utc(2026)).inDays;
  final kullanilan = <int>{};
  final out = <VitrinSlaytVeri>[];
  for (final b in bolumler) {
    final l = b.items
        .where((p) => p.inStock && p.finalPrice > 0 && (p.image ?? '').startsWith('https://') && !kullanilan.contains(p.id))
        .toList();
    if (l.isEmpty) continue;
    final p = l[g % l.length];
    kullanilan.add(p.id);
    out.add(VitrinSlaytVeri(b, p));
  }
  return out;
}

/// Yüzde indirim; %1'in altındaysa ya da indirim yoksa null
int? indirimYuzdesi(ProductCard p) {
  final s = p.special;
  if (s == null || p.price <= 0 || s >= p.price) return null;
  final y = ((1 - s / p.price) * 100).floor();
  return y < 1 ? null : y;
}

class UrunVitrini extends StatefulWidget {
  final List<VitrinSlaytVeri> slaytlar;
  const UrunVitrini(this.slaytlar, {super.key});

  static const gecis = Duration(seconds: 5);

  @override
  State<UrunVitrini> createState() => _UrunVitriniState();
}

class _UrunVitriniState extends State<UrunVitrini> {
  static const _bas = 1000;
  late final PageController _c;
  Timer? _t;
  int _sayfa = 0;
  bool _dokunuyor = false;

  int get _n => widget.slaytlar.length;

  @override
  void initState() {
    super.initState();
    _sayfa = _n > 1 ? _bas * _n : 0;
    _c = PageController(viewportFraction: _n > 1 ? .92 : 1, initialPage: _sayfa);
    _kur();
  }

  void _kur() {
    _t?.cancel();
    if (_n > 1) _t = Timer.periodic(UrunVitrini.gecis, (_) => _ilerle());
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  /// Yalnız Keşfet ekrandayken kayar; "hareketi azalt" açıksa, başka sayfa üstteyse ya da parmak ekrandaysa durur
  void _ilerle() {
    if (!mounted || _dokunuyor || !_c.hasClients || shellTab.value != Shell.tabHome) return;
    if (MediaQuery.of(context).disableAnimations || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final yasam = WidgetsBinding.instance.lifecycleState;
    if (yasam != null && yasam != AppLifecycleState.resumed) return;
    _c.nextPage(duration: const Duration(milliseconds: 650), curve: Curves.easeInOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    if (_n == 0) return const SizedBox.shrink();
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Column(children: [
        SizedBox(
          height: 226,
          child: Listener(
            onPointerDown: (_) => _dokunuyor = true,
            onPointerUp: (_) => _birak(),
            onPointerCancel: (_) => _birak(),
            child: PageView.builder(
              controller: _c,
              itemCount: _n > 1 ? null : 1,
              onPageChanged: (i) => setState(() => _sayfa = i),
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.symmetric(horizontal: _n > 1 ? 5 : 14),
                child: _Slayt(
                  widget.slaytlar[i % _n],
                  renk: vitrinRenkleri[(i % _n) % vitrinRenkleri.length],
                  etkin: i == _sayfa,
                ),
              ),
            ),
          ),
        ),
        if (_n > 1)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _n; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _sayfa % _n ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _sayfa % _n ? vitrinRenkleri[i % vitrinRenkleri.length][0] : const Color(0xFFD5D0C0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }

  void _birak() {
    _dokunuyor = false;
    _kur(); // elle kaydırınca süre baştan başlasın
  }
}

class _Slayt extends StatelessWidget {
  final VitrinSlaytVeri v;
  final List<Color> renk;
  final bool etkin;
  const _Slayt(this.v, {required this.renk, required this.etkin});

  @override
  Widget build(BuildContext context) {
    final p = v.urun;
    final ind = indirimYuzdesi(p);
    final sakin = MediaQuery.of(context).disableAnimations;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: renk[0].withAlpha(90), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: renk)),
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProductScreen(id: p.id, preview: p))),
            child: CustomPaint(
              painter: const _DalgaBoyasi(),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                    builder: (_, k) => Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(20)),
                                child: Text(v.bolum.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: Text(p.name,
                                    maxLines: 4,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.22, fontWeight: FontWeight.w800)),
                              ),
                              if (ind != null)
                                Text(tl(p.price),
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        decoration: TextDecoration.lineThrough,
                                        decorationColor: Colors.white)),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(tl(p.finalPrice),
                                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(height: 7),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(13, 7, 8, 7),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text('Ürünü gör', style: TextStyle(color: renk[0], fontSize: 13, fontWeight: FontWeight.w800)),
                                    Icon(Icons.chevron_right, color: renk[0], size: 18),
                                  ]),
                                ),
                              ),
                            ]),
                          ),
                          const SizedBox(width: 12),
                          // Slayt öne gelince ürün büyüyerek yerine oturur (tek sefer; sürekli hareket yok)
                          AnimatedScale(
                            scale: etkin || sakin ? 1 : .8,
                            duration: Duration(milliseconds: sakin ? 0 : 700),
                            curve: Curves.easeOutBack,
                            child: AnimatedRotation(
                              turns: etkin || sakin ? 0 : .03,
                              duration: Duration(milliseconds: sakin ? 0 : 700),
                              curve: Curves.easeOutBack,
                              child: SizedBox(
                                width: (k.maxWidth * .45).clamp(104.0, 200.0),
                                height: 176,
                                child: Stack(clipBehavior: Clip.none, children: [
                                  Positioned.fill(
                                    child: Container(
                                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                                      padding: const EdgeInsets.all(8),
                                      clipBehavior: Clip.antiAlias,
                                      child: NetImage(p.image, fit: BoxFit.contain),
                                    ),
                                  ),
                                  if (ind != null)
                                    Positioned(
                                      top: -6,
                                      left: -8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                        decoration: BoxDecoration(color: const Color(0xFFFFD60A), borderRadius: BorderRadius.circular(12)),
                                        child: Text('%$ind indirim',
                                            style: const TextStyle(color: Tide.kaya, fontSize: 12, fontWeight: FontWeight.w800)),
                                      ),
                                    ),
                                ]),
                              ),
                            ),
                          ),
                        ])),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Slaytın arkasındaki yumuşak dalga ve baloncuklar
class _DalgaBoyasi extends CustomPainter {
  const _DalgaBoyasi();

  @override
  void paint(Canvas canvas, Size s) {
    final b = Paint()..color = const Color(0x1FFFFFFF);
    canvas.drawCircle(Offset(s.width * .95, s.height * .08), 70, b);
    canvas.drawCircle(Offset(s.width * .46, s.height * .16), 12, b);
    canvas.drawCircle(Offset(s.width * .53, s.height * .34), 6, b);
    final y = s.height * .78;
    canvas.drawPath(
        Path()
          ..moveTo(0, y)
          ..quadraticBezierTo(s.width * .25, y - 26, s.width * .5, y)
          ..quadraticBezierTo(s.width * .75, y + 26, s.width, y)
          ..lineTo(s.width, s.height)
          ..lineTo(0, s.height)
          ..close(),
        b);
  }

  @override
  bool shouldRepaint(_DalgaBoyasi old) => false;
}

/// Vitrinin altındaki kısa bilgi şeridi (sınır mağaza ayarından)
class KargoSeridi extends StatelessWidget {
  const KargoSeridi({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Parilti(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFFD60A), Color(0xFFFFB703)])),
              child: Row(children: [
                const Icon(Icons.local_shipping_rounded, color: Tide.kaya, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${tl(AppConfig.freeShippingLimit).replaceAll(',00', '')} ve üzeri siparişte kargo ücretsiz',
                      style: const TextStyle(color: Tide.kaya, fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Renkli kategori kutuları: üç sütun, her kutu kendi renginde
class CanliKategoriler extends StatelessWidget {
  final List<Category> kategoriler;

  /// Kapağı üründen seçilecek kategoriler için: kategori numarası → ürün resmi
  final Map<int, String> resimler;
  const CanliKategoriler(this.kategoriler, {super.key, this.resimler = const {}});

  @override
  Widget build(BuildContext context) {
    if (kategoriler.isEmpty) return const SizedBox.shrink();
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: kategoriler.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 6 : 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 134,
        ),
        itemBuilder: (_, i) {
          final c = kategoriler[i];
          return Material(
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: vitrinRenkleri[i % vitrinRenkleri.length])),
              child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c))),
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Column(children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                        clipBehavior: Clip.antiAlias,
                        padding: const EdgeInsets.all(4),
                        child: NetImage(resimler[c.id] ?? c.image, fit: BoxFit.contain),
                      ),
                    ),
                    SizedBox(
                      height: 36,
                      child: Center(
                        child: Text(c.name,
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.15, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
