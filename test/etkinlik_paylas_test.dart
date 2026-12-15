import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/etkinlik.dart';
import 'package:kiyidanav/etkinlik_paylas.dart';

const _ornek = Etkinlik(
  id: 27,
  mera: 'Rumeli Feneri Mendirek',
  ulasim: 'Araçla',
  stil: ['LRF', 'Spin'],
  gun: '2026-12-20',
  bas: '06:30',
  bit: '10:00',
  kontenjan: 8,
  gelen: 3,
  aciklama: 'Sabah erken mendirek dibinde istavrit ve levrek için LRF yapacağız. Termos çay bizden, '
      'herkes kendi takımını getirsin. Hava bozarsa grupta haber veririz.',
);

Future<void> _font(String aile, String yol) async {
  final f = File(yol);
  if (!f.existsSync()) return; // yazı tipleri CI'da indirilir; yerelde yoksa varsayılanla çizilir
  final l = FontLoader(aile)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  await l.load();
}

void main() {
  test('paylaşım metni özet + katılım linki içerir, indirme sayfasına gitmez', () {
    final m = etkinlikPaylasimMetni(_ornek);
    expect(m, contains('Rumeli Feneri Mendirek'));
    expect(m, contains('20 Aralık Pazar · 06:30–10:00'));
    expect(m, contains('3/8 kişi · 5 yer kaldı'));
    expect(m, contains('https://kiyidanav.com/etkinlik/?e=27'));
    expect(m, isNot(contains('/uygulama/')));
    expect(m.length, lessThan(600));
  });

  test('katılım linkinden etkinlik numarası', () {
    expect(etkinlikLinkId(Uri.parse('kiyidanav://etkinlik/27')), 27);
    expect(etkinlikLinkId(Uri.parse('kiyidanav://etkinlik?e=27')), 27);
    expect(etkinlikLinkId(Uri.parse('https://kiyidanav.com/etkinlik/?e=27')), 27);
    expect(etkinlikLinkId(Uri.parse('https://www.kiyidanav.com/etkinlik/?e=27')), 27);
    expect(etkinlikLinkId(Uri.parse('kiyidanav://mera')), isNull); // ana ekran kartı
    expect(etkinlikLinkId(Uri.parse('https://kiyidanav.com/uygulama/?k=etkinlik')), isNull);
    expect(etkinlikLinkId(Uri.parse('kiyidanav://etkinlik/0')), isNull);
    expect(etkinlikLinkId(Uri.parse('https://evil.com/etkinlik/?e=27')), isNull);
  });

  test('açıklama kısaltılır', () {
    expect(etkinlikKisaAciklama('a  b\n c'), 'a b c');
    expect(etkinlikKisaAciklama('kelime ' * 40).length, lessThanOrEqualTo(141));
  });

  testWidgets('Instagram hikâye (1080×1920) ve gönderi (1080×1350) görseli', (tester) async {
    await tester.runAsync(() async {
      await _font('Armata', 'assets/fonts/Armata-Regular.ttf');
      await _font('Lobster', 'assets/fonts/Lobster-Regular.ttf');
      final hikaye = await EtkinlikGorseli.ciz(_ornek, hikaye: true);
      final gonderi = await EtkinlikGorseli.ciz(_ornek, hikaye: false);
      for (final b in [hikaye, gonderi]) {
        expect(b.sublist(1, 4), [0x50, 0x4E, 0x47]);
      }
      // PNG başlığındaki boyut
      int gen(List<int> b) => (b[16] << 24) | (b[17] << 16) | (b[18] << 8) | b[19];
      int yuk(List<int> b) => (b[20] << 24) | (b[21] << 16) | (b[22] << 8) | b[23];
      expect([gen(hikaye), yuk(hikaye)], [1080, 1920]);
      expect([gen(gonderi), yuk(gonderi)], [1080, 1350]);
      final dir = Platform.environment['ETK_ORNEK'];
      if (dir != null) {
        Directory(dir).createSync(recursive: true);
        File('$dir/etkinlik-hikaye.png').writeAsBytesSync(hikaye);
        File('$dir/etkinlik-gonderi.png').writeAsBytesSync(gonderi);
        File('$dir/etkinlik-paylasim-metni.txt').writeAsStringSync(etkinlikPaylasimMetni(_ornek));
      }
    });
  });
}
