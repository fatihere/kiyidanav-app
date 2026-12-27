// 1.24.0: Kıyıdabiri sohbetinde değerlendirme kartı ikinci cevaptan sonra çıkar
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/kiyidabiri.dart';
import 'package:kiyidanav/puan_karti.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'kiyidabiri_test.dart' show SahteVeri;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'kb_gizlilik_v1': true});
    PuanKarti.kapandi.value = false;
  });

  final kart = find.text('KıyıdanAv\'ı değerlendir');

  Future<void> sor(WidgetTester t, String metin) async {
    await t.enterText(find.byType(TextField), metin);
    await t.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('ilk cevapta yok, ikinci cevaptan sonra sohbetin altında; kapatılınca geri gelmez', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: KiyidabiriSohbet(veri: SahteVeri()))));
    await t.pump(const Duration(milliseconds: 500));
    expect(kart, findsNothing);
    await sor(t, 'merhaba');
    expect(kart, findsNothing);
    await sor(t, 'kampanya var mı');
    expect(kart, findsOneWidget);
    expect(t.takeException(), isNull);
    //GOLDEN
    await t.tap(find.byTooltip('Kapat'));
    await t.pump(const Duration(milliseconds: 300));
    expect(kart, findsNothing);
    await sor(t, 'teşekkürler');
    expect(kart, findsNothing);
  });

  testWidgets('tekne talebi adımları sürerken çıkmaz', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: KiyidabiriSohbet(veri: SahteVeri()))));
    await t.pump(const Duration(milliseconds: 500));
    await sor(t, 'merhaba');
    await sor(t, 'tekne turu istiyorum');
    expect(kart, findsNothing);
  });
}
