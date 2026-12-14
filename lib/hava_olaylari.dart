/// 1.22: Günün doğa olayları — rüzgâr, fırtına, yağmur, kar, gök gürültüsü, dalga ve sisin
/// saat kaçta başlayıp kaça kadar süreceği (uygulamanın saatlik tahmininden).
/// Eşikler hava uyarılarıyla aynıdır (hamle 55, rüzgâr 30 km/s, dalga 1,2 m) ki kart ve uyarı çelişmesin.
library;

import 'sea.dart';

class HavaOlayi {
  final String tur; // firtina | gokgurultu | ruzgar | yagmur | kar | dalga | sis
  final String ad;
  final DateTime bas; // ilk saat
  final DateTime bit; // son saatin bitişi (son saat + 1)
  final String ayrinti; // en yüksek değer, yön
  final int seviye; // 1 dikkat, 2 tehlike
  const HavaOlayi(this.tur, this.ad, this.bas, this.bit, this.ayrinti, this.seviye);

  /// "14:00 – 19:00", gün dışına taşanlar: "dünden – 03:00", "22:00 – yarın 04:00"
  String aralik(DateTime gun, {DateTime? simdi}) {
    final g0 = DateTime(gun.year, gun.month, gun.day);
    final g1 = g0.add(const Duration(days: 1));
    String hh(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:00';
    final suruyor = simdi != null && !bas.isAfter(simdi) && bit.isAfter(simdi) && DateUtils0.ayniGun(simdi, g0);
    final a = suruyor
        ? 'Şu an'
        : bas.isBefore(g0)
            ? 'Önceki günden'
            : hh(bas);
    final b = bit.isAfter(g1) ? 'ertesi gün ${hh(bit)}' : (bit == g1 ? '24:00' : hh(bit));
    return '$a – $b';
  }
}

/// Flutter'a bağlanmadan gün karşılaştırması
class DateUtils0 {
  static bool ayniGun(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

const _yonler = ['Yıldız', 'Poyraz', 'Gündoğusu', 'Keşişleme', 'Kıble', 'Lodos', 'Günbatısı', 'Karayel'];
String _yon(int? d) => d == null ? '' : _yonler[((d % 360) / 45).round() % 8];

bool _kar(HourForecast h) {
  final c = h.weatherCode;
  return (h.snowCm ?? 0) > 0 || (c != null && ((c >= 71 && c <= 77) || c == 85 || c == 86));
}

bool _gokgurultu(HourForecast h) {
  final c = h.weatherCode;
  return c != null && c >= 95 && c <= 99;
}

bool _sis(HourForecast h) => h.weatherCode == 45 || h.weatherCode == 48;

/// Koşulu sağlayan saatleri aralıklara böler (1 saatlik boşluk aynı olay sayılır)
List<List<HourForecast>> _kosular(List<HourForecast> saatler, bool Function(HourForecast) p) {
  final out = <List<HourForecast>>[];
  List<HourForecast>? cur;
  DateTime? sonBit;
  for (final h in saatler) {
    if (!p(h)) continue;
    if (cur != null && sonBit != null && !h.time.isAfter(sonBit.add(const Duration(hours: 1)))) {
      cur.add(h);
    } else {
      cur = [h];
      out.add(cur);
    }
    sonBit = h.time.add(const Duration(hours: 1));
  }
  return out;
}

/// [gun] tarihine değen olaylar (başlangıca göre sıralı). [saatler] bugünün 00:00'ından itibaren saatlik seri.
List<HavaOlayi> gunOlaylari(List<HourForecast> saatler, DateTime gun, {bool strait = false}) {
  if (saatler.isEmpty) return const [];
  final g0 = DateTime(gun.year, gun.month, gun.day);
  final g1 = g0.add(const Duration(days: 1));
  final out = <HavaOlayi>[];

  void ekle(String tur, String ad, bool Function(HourForecast) p, String Function(List<HourForecast>) ayrinti,
      int Function(List<HourForecast>) seviye) {
    for (final k in _kosular(saatler, p)) {
      final bas = k.first.time, bit = k.last.time.add(const Duration(hours: 1));
      if (!bit.isAfter(g0) || !bas.isBefore(g1)) continue;
      out.add(HavaOlayi(tur, ad, bas, bit, ayrinti(k), seviye(k)));
    }
  }

  double enCok(List<HourForecast> k, double? Function(HourForecast) f) =>
      k.map((h) => f(h) ?? 0).fold<double>(0, (a, b) => a > b ? a : b);
  HourForecast tepe(List<HourForecast> k, double? Function(HourForecast) f) =>
      k.reduce((a, b) => (f(b) ?? 0) > (f(a) ?? 0) ? b : a);

  ekle('firtina', 'Fırtına (sert hamle)', (h) => (h.gustKmh ?? 0) >= 55, (k) {
    final t = tepe(k, (h) => h.gustKmh);
    return 'hamle en çok ${t.gustKmh!.round()} km/s ${_yon(t.windDir)}'.trim();
  }, (_) => 2);
  ekle('gokgurultu', 'Gök gürültülü sağanak', _gokgurultu, (k) => 'yıldırım riski; açık kıyıda ve karbon kamışla durma', (_) => 2);
  ekle('ruzgar', 'Sert rüzgâr', (h) => (h.effectiveWind ?? 0) >= 30, (k) {
    final t = tepe(k, (h) => h.effectiveWind);
    return 'en çok ${t.effectiveWind!.round()} km/s ${_yon(t.windDir)}'.trim();
  }, (k) => enCok(k, (h) => h.effectiveWind) >= 45 ? 2 : 1);
  ekle('yagmur', 'Yağmur', (h) => (h.rainMm ?? 0) >= 0.2 && !_kar(h), (k) {
    final top = k.fold<double>(0, (a, h) => a + (h.rainMm ?? 0));
    final m = enCok(k, (h) => h.rainMm);
    return 'toplam ${top.toStringAsFixed(top < 10 ? 1 : 0)} mm, en çok ${m.toStringAsFixed(1)} mm/saat'
        '${m >= 4 ? ' (kuvvetli)' : ''}';
  }, (k) => enCok(k, (h) => h.rainMm) >= 4 ? 2 : 1);
  ekle('kar', 'Kar', _kar, (k) {
    final top = k.fold<double>(0, (a, h) => a + (h.snowCm ?? 0));
    return top > 0 ? 'toplam ${top.toStringAsFixed(1)} cm' : 'karla karışık yağış';
  }, (k) => k.fold<double>(0, (a, h) => a + (h.snowCm ?? 0)) >= 2 ? 2 : 1);
  if (!strait) {
    ekle('dalga', 'Yüksek dalga', (h) => (h.waveM ?? 0) >= 1.2,
        (k) => 'en çok ${enCok(k, (h) => h.waveM).toStringAsFixed(1)} m', (k) => enCok(k, (h) => h.waveM) >= 2 ? 2 : 1);
  }
  ekle('sis', 'Sis', _sis, (k) => 'görüş düşük; kayalıkta ve mendirekte dikkat', (_) => 1);

  out.sort((a, b) => a.bas.compareTo(b.bas));
  return out;
}

/// Olay yokken de liste boş kalmasın: rüzgâr, yağış ve dalga için gün özeti satırları
List<String> sakinSatirlar(List<HourForecast> saatler, DateTime gun, List<HavaOlayi> olaylar, {bool strait = false}) {
  final g0 = DateTime(gun.year, gun.month, gun.day);
  final g1 = g0.add(const Duration(days: 1));
  final gs = saatler.where((h) => !h.time.isBefore(g0) && h.time.isBefore(g1)).toList();
  if (gs.isEmpty) return const [];
  final turler = olaylar.map((o) => o.tur).toSet();
  final out = <String>[];
  if (!turler.contains('ruzgar') && !turler.contains('firtina')) {
    final t = gs.reduce((a, b) => (b.effectiveWind ?? 0) > (a.effectiveWind ?? 0) ? b : a);
    final w = t.effectiveWind;
    if (w != null) {
      out.add('Rüzgâr gün boyu ${w < 12 ? 'hafif' : 'orta'}; en çok ${w.round()} km/s ${_yon(t.windDir)} '
              '(${t.time.hour.toString().padLeft(2, '0')}:00 civarı)'
          .replaceAll('  ', ' '));
    }
  }
  if (!turler.contains('yagmur') && !turler.contains('kar') && !turler.contains('gokgurultu')) {
    out.add('Yağış beklenmiyor');
  }
  if (strait) {
    out.add('Dalga: Boğaz/körfez içi — dalga modeli dar suyu çözümlemez; rüzgâr yönü ve akıntı belirleyici');
  } else if (!turler.contains('dalga')) {
    final v = gs.map((h) => h.waveM).whereType<double>().fold<double?>(null, (a, b) => a == null || b > a ? b : a);
    if (v != null) out.add('Dalga en çok ${v.toStringAsFixed(1)} m');
  }
  return out;
}
