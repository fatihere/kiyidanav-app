// 1.20.0: üye olmayan Keşfet, Sepet ve Hesabım'ın sipariş bölümlerini görür;
// mera bilgileri, KıyıdanPaylaş ve mera/topluluk bölümleri yalnız üyelere.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/app_state.dart';
import 'package:kiyidanav/mera.dart';
import 'package:kiyidanav/screens/account_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _ac(WidgetTester t) async {
  await t.binding.setSurfaceSize(const Size(420, 3000));
  await t.pumpWidget(const MaterialApp(home: AccountScreen()));
  await t.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appState.load();
  });

  testWidgets('Hesabım: üye olmayan yalnız sipariş/hesap bölümlerini görür', (t) async {
    memberNotifier.value = false;
    await _ac(t);
    expect(find.text('Siparişlerim'), findsOneWidget);
    expect(find.text('Adreslerim'), findsOneWidget);
    expect(find.text('Üyelere özel bölümler'), findsOneWidget);
    expect(find.text('Badimi bul'), findsNothing);
    expect(find.text('Mesajlarım'), findsNothing);
    expect(find.text('Profilim (fotoğraf, balıkçı bilgileri)'), findsNothing);
    expect(find.text('Son 7 gün · hava ve mera raporu'), findsNothing);
  });

  testWidgets('Hesabım: üye girişi yapınca mera ve topluluk bölümleri açılır', (t) async {
    memberNotifier.value = false;
    await _ac(t);
    memberNotifier.value = true;
    await t.pump();
    expect(find.text('Üyelere özel bölümler'), findsNothing);
    expect(find.text('Mesajlarım'), findsOneWidget);
    expect(find.text('Son 7 gün · hava ve mera raporu'), findsOneWidget);
  });

  testWidgets('MemberGate: üye olmayanda içerik hiç kurulmaz', (t) async {
    memberNotifier.value = false;
    var kuruldu = false;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MemberGate(
                title: 'KıyıdanPaylaş üyelere özel',
                child: Builder(builder: (_) {
                  kuruldu = true;
                  return const Text('akış');
                })))));
    expect(find.text('KıyıdanPaylaş üyelere özel'), findsOneWidget);
    expect(kuruldu, isFalse);
    memberNotifier.value = true;
    await t.pump();
    expect(find.text('akış'), findsOneWidget);
  });
}
