// 1.25.0: Keşfet'in renkli ürün vitrini
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/models.dart';
import 'package:kiyidanav/vitrin.dart';

ProductCard _u(int id, {double fiyat = 1000, double? ind, bool stok = true, String? resim = 'https://x/y.png'}) =>
    ProductCard(id: id, name: 'Çok uzun adlı bir spin olta seti ve makinesi 270cm 15-40gr $id', image: resim, price: fiyat, special: ind, inStock: stok);

void main() {
  test('stokta olmayan ve resimsiz ürün vitrine girmez, aynı ürün iki kez çıkmaz, her gün değişir', () {
    final b = [
      HomeSection(id: 1, title: 'A', items: [_u(1, stok: false), _u(2, resim: null), _u(3), _u(4)]),
      HomeSection(id: 2, title: 'B', items: [_u(3), _u(4)]),
      HomeSection(id: 3, title: 'C', items: [_u(9, stok: false)]),
    ];
    final bugun = vitrinSec(b, DateTime(2026, 12, 28)), yarin = vitrinSec(b, DateTime(2026, 12, 29));
    expect(bugun.map((v) => v.urun.id).toSet(), {3, 4});
    expect(bugun.first.urun.id, isNot(yarin.first.urun.id));
  });

  test('indirim yalnız gerçek indirimde', () {
    expect(indirimYuzdesi(_u(1)), isNull);
    expect(indirimYuzdesi(_u(1, ind: 1000)), isNull);
    expect(indirimYuzdesi(_u(1, ind: 999)), isNull);
    expect(indirimYuzdesi(_u(1, ind: 750)), 25);
  });

  final slayt = vitrinSec([
    HomeSection(id: 1, title: 'Hazır Olta Setleri', items: [_u(1, ind: 750)]),
    HomeSection(id: 2, title: 'LRF', items: [_u(2)]),
  ], DateTime(2026, 12, 28));

  Widget kur({bool sakin = false, double yazi = 1}) => MaterialApp(
        builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: sakin, textScaler: TextScaler.linear(yazi)), child: w!),
        home: Scaffold(body: SingleChildScrollView(child: Column(children: [UrunVitrini(slayt), const KargoSeridi()]))),
      );
  int sayfa(WidgetTester t) => t.widget<PageView>(find.byType(PageView)).controller!.page!.round();

  testWidgets('5 saniyede bir kendiliğinden kayar; hareketi azalt açıksa kaymaz', (t) async {
    await t.pumpWidget(kur());
    final ilk = sayfa(t);
    expect(find.text('%25 indirim'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(sayfa(t), ilk + 1);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(kur(sakin: true));
    final s = sayfa(t);
    await t.pump(const Duration(seconds: 6));
    await t.pump(const Duration(seconds: 1));
    expect(sayfa(t), s);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('dar telefonda ve büyük yazıda taşmaz', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(kur(yazi: 1.8));
    await t.pump();
    expect(t.takeException(), isNull);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: CanliKategoriler([for (var i = 0; i < 6; i++) Category(id: i, name: 'Uzun kategori adı $i')])))));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
