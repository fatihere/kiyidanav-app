import 'package:flutter_test/flutter_test.dart';
import 'package:kiyidanav/balik_rehberi.dart';
import 'package:kiyidanav/gelgit.dart';
import 'package:kiyidanav/hava_olaylari.dart';
import 'package:kiyidanav/sea.dart';

final _g = DateTime(2026, 12, 12);

List<HourForecast> _seri(HourForecast Function(DateTime t, int i) f, {int saat = 48}) =>
    [for (var i = 0; i < saat; i++) f(_g.add(Duration(hours: i)), i)];

void main() {
  group('1.22 sezonu biten popüler türler', () {
    final kb = spots.firstWhere((e) => e.name == 'Kilitbahir');
    final aralik = DateTime(2026, 12, 12, 10);

    test('Kilitbahir Aralık: çipura ana listede değil, "sezonu bitti" bölümünde', () {
      expect(balikBolgesi(kb), 'Kuzey Ege (Enez–Çanakkale)');
      final b = sezonuBitenler(kb, aralik);
      final c = b.firstWhere((e) => e.tur == 'cupra');
      expect(c.neden, "Sezonu Kasım'da bitti · yeniden Mayıs'ta");
      expect(b.map((e) => e.tur), containsAll(['lidaki', 'mirmir']));
      expect(avIhtimali(balikBolgesi(kb), 'cupra', aralik), closeTo(0.9, 1e-9));
    });

    test('İstanbul Aralık: palamut sezonu bitti, lüfer ve istavrit yaygın', () {
      final kartal = spots.firstWhere((e) => e.name == 'Kartal');
      expect(sezonuBitenler(kartal, aralik).map((e) => e.tur), contains('palamut'));
      expect(bolgeTurleri(kartal, aralik).take(3), containsAll(['istavrit', 'lufer']));
      expect(sezonuBitenler(kartal, aralik).map((e) => e.tur), isNot(contains('lufer')));
    });

    test('Eceabat ve Çanakkale de Kuzey Ege', () {
      for (final ad in ['Eceabat', 'Çanakkale', 'Kepez', 'Gelibolu', 'Lapseki']) {
        expect(balikBolgesi(spots.firstWhere((e) => e.name == ad)), 'Kuzey Ege (Enez–Çanakkale)', reason: ad);
      }
    });

    test('gelgit kartı İstanbul\'da çipurayı göstermez, Kilitbahir\'de gösterir', () {
      expect(gelgitTurleriMera(kb, aralik).map((e) => e.ad), contains('Çipura'));
      final kartal = spots.firstWhere((e) => e.name == 'Kartal');
      expect(gelgitTurleriMera(kartal, aralik).map((e) => e.ad), isNot(contains('Çipura')));
    });
  });

  group('1.22 doğa olayları', () {
    test('rüzgâr ve yağmur başlangıç–bitiş saati', () {
      final s = _seri((t, i) => HourForecast(
          time: t,
          windKmh: (i >= 9 && i <= 15) ? 38 : 10,
          windDir: 45,
          rainMm: (i >= 14 && i <= 18) ? 1.5 : 0));
      final l = gunOlaylari(s, _g);
      final r = l.firstWhere((o) => o.tur == 'ruzgar');
      expect(r.aralik(_g), '09:00 – 16:00');
      expect(r.ayrinti, contains('Poyraz'));
      final y = l.firstWhere((o) => o.tur == 'yagmur');
      expect(y.aralik(_g), '14:00 – 19:00');
    });

    test('gece yarısını aşan olay ertesi güne yazılır, 1 saatlik boşluk birleşir', () {
      final s = _seri((t, i) => HourForecast(time: t, gustKmh: (i >= 21 && i <= 27 && i != 23) ? 70 : 10));
      final f = gunOlaylari(s, _g).firstWhere((o) => o.tur == 'firtina');
      expect(f.aralik(_g), '21:00 – ertesi gün 04:00');
      expect(f.seviye, 2);
      // ertesi gün aynı olay "önceki günden" başlar
      final f2 = gunOlaylari(s, _g.add(const Duration(days: 1))).firstWhere((o) => o.tur == 'firtina');
      expect(f2.aralik(_g.add(const Duration(days: 1))), 'Önceki günden – 04:00');
    });

    test('kar, sis ve gök gürültüsü hava kodundan', () {
      final s = _seri((t, i) => HourForecast(
          time: t, snowCm: (i >= 3 && i <= 5) ? 0.6 : 0, rainMm: (i >= 3 && i <= 5) ? 0.8 : 0, weatherCode: i == 8 ? 45 : (i == 12 ? 95 : 1)));
      final l = gunOlaylari(s, _g);
      expect(l.map((o) => o.tur), containsAll(['kar', 'sis', 'gokgurultu']));
      expect(l.where((o) => o.tur == 'yagmur'), isEmpty); // kar saatleri yağmur sayılmaz
      expect(l.firstWhere((o) => o.tur == 'kar').aralik(_g), '03:00 – 06:00');
    });

    test('boğazda dalga olayı yok; sakin gün özeti boş kalmaz', () {
      final s = _seri((t, i) => HourForecast(time: t, windKmh: 14, windDir: 200, waveM: 2.0));
      final l = gunOlaylari(s, _g, strait: true);
      expect(l, isEmpty);
      final sakin = sakinSatirlar(s, _g, l, strait: true);
      expect(sakin.join(' '), contains('Rüzgâr gün boyu orta'));
      expect(sakin.join(' '), contains('Yağış beklenmiyor'));
      expect(sakin.join(' '), contains('Boğaz'));
      expect(gunOlaylari(s, _g).map((o) => o.tur), contains('dalga'));
    });

    test('bugün süren olay "Şu an" ile başlar', () {
      final s = _seri((t, i) => HourForecast(time: t, windKmh: (i >= 6 && i <= 12) ? 35 : 5));
      final r = gunOlaylari(s, _g).first;
      expect(r.aralik(_g, simdi: _g.add(const Duration(hours: 9, minutes: 20))), 'Şu an – 13:00');
    });
  });
}
