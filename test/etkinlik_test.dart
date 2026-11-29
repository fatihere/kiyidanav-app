import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/etkinlik.dart';

void main() {
  test('sunucu yanıtı çözülür', () {
    final e = Etkinlik.json({
      'id': '12',
      'mera': 'Sarayburnu',
      'lat': 41.015,
      'lon': '28.984',
      'ulasim': 'Toplu taşıma',
      'stil': ['LRF', 'Spin'],
      'gun': '2026-12-06',
      'bas': '06:00',
      'bit': '10:00',
      'kontenjan': 8,
      'sahip': {'id': 3, 'ad': 'Ömer Zengin', 'avatar': ''},
      'gelen': '8',
      'cevabim': 'geliyorum',
      'aktif': true,
      'fotolar': [
        {'id': 1, 'url': 'https://x/a.webp'}
      ],
      'katilimcilar': [
        {'id': 3, 'ad': 'Ömer Zengin'}
      ],
    });
    expect(e.id, 12);
    expect(e.lon, 28.984);
    expect(e.dolu, isTrue);
    expect(e.stil, ['LRF', 'Spin']);
    expect(e.sahipAd, 'Ömer Zengin');
    expect(e.saatYazi, '06:00–10:00');
    expect(e.fotolar.single.url, 'https://x/a.webp');
    expect(e.katilimcilar.single.ad, 'Ömer Zengin');
  });

  test('tarih Türkçe yazılır', () {
    expect(etkinlikTarih('2026-12-06'), '6 Aralık Pazar');
    expect(etkinlikTarih('bozuk'), 'bozuk');
  });
}
