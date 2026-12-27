import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/puan_iste.dart';
import 'package:kiyidanav/puan_karti.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PuanKarti.kapandi.value = false;
  });

  Future<void> kur(WidgetTester t, {Future<void> Function()? ac}) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: PuanKarti(key: UniqueKey(), magazayiAc: ac ?? () async {}))));
    await t.pumpAndSettle();
  }

  final baslik = find.text('KıyıdanAv\'ı değerlendir');

  testWidgets('düğme mağazayı açar, kart bir daha çıkmaz, pencere de hemen açılmaz', (t) async {
    var acildi = 0, pencere = 0;
    PuanIste.magazaPenceresi = () async {
      pencere++;
      return true;
    };
    await kur(t, ac: () async => acildi++);
    expect(baslik, findsOneWidget);
    await t.tap(find.textContaining('Puan ver ve yorum yaz'));
    await t.pumpAndSettle();
    expect(acildi, 1);
    expect(baslik, findsNothing);
    PuanKarti.kapandi.value = false; // uygulama yeniden açıldı: kayıttan da okunmalı
    await kur(t);
    expect(baslik, findsNothing);
    for (var i = 1; i <= 4; i++) {
      await PuanIste.raporOkundu(simdi: DateTime.now().add(Duration(days: i)));
    }
    expect(pencere, 0);
  });

  testWidgets('çarpıya basınca kapanır ve kapalı kalır', (t) async {
    await kur(t);
    await t.tap(find.byTooltip('Kapat'));
    await t.pumpAndSettle();
    PuanKarti.kapandi.value = false;
    await kur(t);
    expect(baslik, findsNothing);
  });

  testWidgets('mağaza açılamazsa kart kalır', (t) async {
    await kur(t, ac: () async => throw StateError('yok'));
    await t.tap(find.textContaining('Puan ver ve yorum yaz'));
    await t.pumpAndSettle();
    expect(baslik, findsOneWidget);
    expect(find.textContaining('Mağaza açılamadı'), findsOneWidget);
  });

  testWidgets('dar ekranda ve büyük yazıda taşmaz', (t) async {
    t.view.physicalSize = const Size(320, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.6)), child: w!),
      home: const Scaffold(body: SingleChildScrollView(child: PuanKarti())),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
