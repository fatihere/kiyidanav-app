import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cevrimdisi.dart';

/// Bölgeler. İlk ikisi (İstanbul yakaları) herkese açık; diğerleri üye girişiyle açılır.
enum Side {
  anadolu('Anadolu Yakası', true),
  avrupa('Avrupa Yakası', true),
  karadeniz('Karadeniz', false),
  izmit('İzmit Körfezi', false),
  trakya('Trakya', false),
  guneyMarmara('G. Marmara - Çanakkale', false),
  ege('Ege', false),
  guneyEge('Güney Ege', false),
  akdeniz('Akdeniz', false);

  final String label;
  final bool public;
  const Side(this.label, this.public);
}

class Spot {
  final String name;
  final double lat;
  final double lon;
  final Side side;
  /// Boğaz/körfez içi: dalga modelleri dar suları çözümlemez, dalga yerine rüzgâr/akıntı esas alınır
  final bool strait;
  /// Korunaklı su etiketi (Boğaz, Körfez)
  final String shelter;
  /// Haritadan seçilen nokta: bilgileri (kıyı yönü, kesit, avlar) en yakın kayıtlı meradan alınır
  final String? ref;
  /// Deniz verisinin alınacağı nokta (iğne karadaysa en yakın meranın denizi)
  final double? seaLat;
  final double? seaLon;
  const Spot(this.name, this.lat, this.lon, this.side,
      {this.strait = false, this.shelter = 'Boğaz', this.ref, this.seaLat, this.seaLon});

  /// Panel ve av kayıtlarında kullanılan mera adı (haritadan seçilen noktada en yakın mera)
  String get key => ref ?? name;
  bool get custom => ref != null;

  /// Haritada iğnenin bırakıldığı nokta; en yakın kayıtlı meranın özelliklerini taşır.
  /// 1.13.2: [ad] haritadan öğrenilen gerçek yer adıdır (ör. "Anadolu Kavağı"); yoksa "X yakını".
  /// Hava ve deniz tahmini iğnenin kendi noktasından alınır (deniz verisi yoksa en yakın meranın denizi).
  factory Spot.pin(double lat, double lon, Spot near, {String? ad, Side? side}) =>
      Spot((ad == null || ad.trim().isEmpty) ? '${near.name} yakını' : ad.trim(), lat, lon, side ?? near.side,
          strait: near.strait, shelter: near.shelter, ref: near.name, seaLat: near.lat, seaLon: near.lon);

  /// Haritadan öğrenilmiş, adı olan mera (Meralarım)
  bool get ogrenilmis => custom && !name.endsWith(' yakını');

  /// 1.14.0: Kullanıcının haritada işaretlediği "nokta meran" (hazır listedeki meralardan biri değil)
  bool get nokta => custom;

  /// Aynı nokta mı? (ad + koordinat; hazır meralarda ad)
  bool ayni(Spot o) => spotToKey(this) == spotToKey(o);
}

/// "📌 Nokta meran" rozeti (ana sayfa deniz kartı, konum şeridi, Mera Bilgisi)
const noktaMeraEtiketi = 'Nokta meran';

/// Anadolu yakası: Riva'dan Darıca'ya (kırmızı hat)
/// Avrupa yakası: Rumelifeneri'nden Semizkum'a (sarı hat)
const spots = [
  Spot('Riva', 41.225, 29.225, Side.anadolu),
  Spot('Anadolu Kavağı', 41.172, 29.088, Side.anadolu, strait: true), // 1.16.0
  Spot('Kanlıca', 41.100, 29.067, Side.anadolu, strait: true), // 1.16.0
  Spot('Beykoz', 41.132, 29.100, Side.anadolu, strait: true),
  Spot('Üsküdar', 41.025, 29.012, Side.anadolu),
  Spot('Çengelköy', 41.051, 29.055, Side.anadolu, strait: true), // 1.16.0
  Spot('Moda', 40.980, 29.025, Side.anadolu),
  Spot('Caddebostan', 40.967, 29.066, Side.anadolu), // 1.16.0
  Spot('Bostancı', 40.953, 29.095, Side.anadolu), // 1.16.0
  Spot('Maltepe', 40.920, 29.130, Side.anadolu),
  Spot('Kınalıada', 40.909, 29.049, Side.anadolu), // 1.16.0
  Spot('Heybeliada', 40.876, 29.089, Side.anadolu), // 1.16.0
  Spot('Büyükada', 40.859, 29.121, Side.anadolu), // 1.16.0
  Spot('Kartal', 40.885, 29.185, Side.anadolu),
  Spot('Pendik', 40.870, 29.235, Side.anadolu),
  Spot('Tuzla', 40.815, 29.300, Side.anadolu),
  Spot('Darıca', 40.760, 29.380, Side.anadolu),
  Spot('Rumelifeneri', 41.235, 29.110, Side.avrupa),
  Spot('Garipçe', 41.214, 29.108, Side.avrupa),
  Spot('Rumelikavağı', 41.182, 29.072, Side.avrupa, strait: true), // 1.16.0
  Spot('Tarabya', 41.134, 29.046, Side.avrupa, strait: true), // 1.16.0
  Spot('Sarıyer', 41.168, 29.057, Side.avrupa, strait: true),
  Spot('Bebek', 41.077, 29.044, Side.avrupa, strait: true),
  Spot('Karaköy', 41.021, 28.975, Side.avrupa),
  Spot('Yenikapı', 41.002, 28.950, Side.avrupa),
  Spot('Bakırköy', 40.975, 28.870, Side.avrupa),
  Spot('Florya', 40.968, 28.795, Side.avrupa),
  Spot('Avcılar', 40.975, 28.715, Side.avrupa),
  Spot('Büyükçekmece', 41.010, 28.585, Side.avrupa),
  Spot('Kumburgaz', 41.030, 28.454, Side.avrupa), // 1.16.0
  Spot('Selimpaşa', 41.055, 28.368, Side.avrupa), // 1.16.0
  Spot('Semizkum', 41.043, 28.470, Side.avrupa),

  // Karadeniz: İğneada (Kırklareli) - Kemalpaşa (Artvin)
  Spot('İğneada', 41.872, 28.005, Side.karadeniz),
  Spot('Kıyıköy', 41.632, 28.098, Side.karadeniz),
  Spot('Yalıköy', 41.515, 28.285, Side.karadeniz),
  Spot('Karaburun', 41.360, 28.690, Side.karadeniz),
  Spot('Kilyos', 41.258, 29.025, Side.karadeniz),
  Spot('Şile', 41.185, 29.610, Side.karadeniz),
  Spot('Ağva', 41.138, 29.857, Side.karadeniz), // 1.16.0
  Spot('Bağırganlı', 41.134, 30.020, Side.karadeniz), // 1.17.1 Kandıra
  Spot('Seyrek', 41.135, 30.101, Side.karadeniz), // 1.17.1 Kandıra
  Spot('Sarısu', 41.139, 30.149, Side.karadeniz), // 1.17.1 Kandıra
  Spot('Kerpe', 41.159, 30.195, Side.karadeniz), // 1.16.0
  Spot('Kumcağız', 41.162, 30.225, Side.karadeniz), // 1.17.1 Kandıra
  Spot('Kefken', 41.182, 30.240, Side.karadeniz),
  Spot('Cebeci', 41.193, 30.258, Side.karadeniz), // 1.17.1 Kandıra
  Spot('Uzunkum', 41.203, 30.279, Side.karadeniz), // 1.17.1 Kandıra, Uzunkum Tabiat Parkı
  Spot('Karasu', 41.120, 30.690, Side.karadeniz),
  Spot('Kocaali', 41.072, 30.930, Side.karadeniz), // 1.17.1 Sakarya
  Spot('Akçakoca', 41.095, 31.120, Side.karadeniz),
  Spot('Ereğli', 41.283, 31.418, Side.karadeniz), // 1.16.0
  Spot('Alaplı', 41.181, 31.385, Side.karadeniz), // 1.16.0
  Spot('Zonguldak', 41.465, 31.785, Side.karadeniz),
  Spot('Filyos', 41.554, 32.024, Side.karadeniz), // 1.16.0
  Spot('Amasra', 41.755, 32.385, Side.karadeniz),
  Spot('Kurucaşile', 41.838, 32.716, Side.karadeniz), // 1.16.0
  Spot('Cide', 41.905, 33.005, Side.karadeniz),
  Spot('Abana', 41.979, 34.011, Side.karadeniz), // 1.16.0
  Spot('Türkeli', 41.948, 34.339, Side.karadeniz), // 1.16.0
  Spot('Ayancık', 41.945, 34.586, Side.karadeniz), // 1.16.0
  Spot('Doğanyurt', 42.005, 33.460, Side.karadeniz), // 1.16.0
  Spot('İnebolu', 41.985, 33.765, Side.karadeniz),
  Spot('Sinop', 42.025, 35.160, Side.karadeniz),
  Spot('Yakakent', 41.633, 35.529, Side.karadeniz), // 1.16.0
  Spot('Gerze', 41.804, 35.201, Side.karadeniz), // 1.16.0
  Spot('Samsun', 41.300, 36.350, Side.karadeniz),
  Spot('Atakum', 41.330, 36.270, Side.karadeniz), // 1.16.0
  Spot('Ünye', 41.140, 37.290, Side.karadeniz),
  Spot('Fatsa', 41.029, 37.500, Side.karadeniz), // 1.16.0
  Spot('Perşembe', 41.066, 37.771, Side.karadeniz), // 1.16.0
  Spot('Ordu', 41.000, 37.890, Side.karadeniz),
  Spot('Bulancak', 40.938, 38.231, Side.karadeniz), // 1.16.0
  Spot('Giresun', 40.925, 38.400, Side.karadeniz),
  Spot('Trabzon', 41.010, 39.730, Side.karadeniz),
  Spot('Yomra', 40.953, 39.855, Side.karadeniz), // 1.16.0
  Spot('Görele', 41.031, 39.003, Side.karadeniz), // 1.16.0
  Spot('Tirebolu', 41.007, 38.814, Side.karadeniz), // 1.16.0
  Spot('Akçaabat', 41.021, 39.571, Side.karadeniz), // 1.16.0
  Spot('Of', 40.941, 40.259, Side.karadeniz), // 1.16.0
  Spot('Sürmene', 40.906, 40.128, Side.karadeniz), // 1.16.0
  Spot('Rize', 41.035, 40.520, Side.karadeniz),
  Spot('Ardeşen', 41.191, 40.979, Side.karadeniz), // 1.16.0
  Spot('Pazar', 41.180, 40.887, Side.karadeniz), // 1.16.0
  Spot('Fındıklı', 41.269, 41.140, Side.karadeniz), // 1.16.0
  Spot('Hopa', 41.410, 41.415, Side.karadeniz),
  Spot('Arhavi', 41.351, 41.305, Side.karadeniz), // 1.16.0
  Spot('Kemalpaşa', 41.495, 41.525, Side.karadeniz),

  // İzmit Körfezi: Darıca - Dereköy (Karamürsel)
  Spot('Eskihisar', 40.765, 29.425, Side.izmit, strait: true, shelter: 'Körfez'),
  Spot('Dilovası', 40.789, 29.542, Side.izmit, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Tavşancıl', 40.771, 29.572, Side.izmit, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Hereke', 40.787, 29.625, Side.izmit, strait: true, shelter: 'Körfez'),
  Spot('İzmit', 40.755, 29.935, Side.izmit, strait: true, shelter: 'Körfez'),
  Spot('Değirmendere', 40.720, 29.781, Side.izmit, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Halıdere', 40.716, 29.752, Side.izmit, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Gölcük', 40.722, 29.822, Side.izmit, strait: true, shelter: 'Körfez'),
  Spot('Karamürsel', 40.697, 29.612, Side.izmit, strait: true, shelter: 'Körfez'),
  Spot('Hersek', 40.724, 29.504, Side.izmit, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Dereköy', 40.700, 29.525, Side.izmit, strait: true, shelter: 'Körfez'),

  // Trakya: Gümüşyaka (Silivri) - Gaziömerbey (Enez)
  Spot('Silivri', 41.065, 28.250, Side.trakya),
  Spot('Gümüşyaka', 41.055, 28.030, Side.trakya),
  Spot('Marmaraereğlisi', 40.962, 27.955, Side.trakya),
  Spot('Tekirdağ', 40.968, 27.515, Side.trakya),
  Spot('Barbaros', 40.906, 27.467, Side.trakya), // 1.16.0
  Spot('Kumbağ', 40.862, 27.455, Side.trakya),
  Spot('Mürefte', 40.662, 27.240, Side.trakya),
  Spot('Şarköy', 40.607, 27.115, Side.trakya),
  Spot('Bolayır', 40.515, 26.757, Side.trakya), // 1.16.0
  Spot('Gelibolu', 40.405, 26.672, Side.trakya, strait: true),
  Spot('Eceabat', 40.185, 26.352, Side.trakya, strait: true),
  Spot('Saros', 40.662, 26.580, Side.trakya),
  Spot('Enez', 40.700, 26.070, Side.trakya),

  // Güney Marmara ve Çanakkale: Altınova (Yalova) - Küçükkuyu (Ayvacık)
  Spot('Altınova', 40.705, 29.505, Side.guneyMarmara, strait: true, shelter: 'Körfez'),
  Spot('Yalova', 40.668, 29.280, Side.guneyMarmara),
  Spot('Çınarcık', 40.645, 29.125, Side.guneyMarmara), // 1.16.0
  Spot('Armutlu', 40.530, 28.825, Side.guneyMarmara),
  Spot('Esenköy', 40.617, 28.957, Side.guneyMarmara), // 1.16.0
  Spot('Gemlik', 40.440, 29.130, Side.guneyMarmara, strait: true, shelter: 'Körfez'),
  Spot('Kumyaka', 40.384, 28.825, Side.guneyMarmara, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Zeytinbağı', 40.391, 28.796, Side.guneyMarmara, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Mudanya', 40.385, 28.880, Side.guneyMarmara),
  Spot('Bandırma', 40.365, 27.975, Side.guneyMarmara),
  Spot('Erdek', 40.400, 27.790, Side.guneyMarmara),
  Spot('Marmara Adası', 40.586, 27.555, Side.guneyMarmara), // 1.16.0
  Spot('Avşa', 40.501, 27.495, Side.guneyMarmara), // 1.16.0
  Spot('Karabiga', 40.415, 27.300, Side.guneyMarmara),
  Spot('Lapseki', 40.350, 26.690, Side.guneyMarmara, strait: true),
  Spot('Şevketiye', 40.396, 26.872, Side.guneyMarmara, strait: true), // 1.16.0
  Spot('Çardak', 40.385, 26.715, Side.guneyMarmara, strait: true), // 1.16.0
  Spot('Çanakkale', 40.150, 26.400, Side.guneyMarmara, strait: true),
  Spot('Kilitbahir', 40.149, 26.381, Side.guneyMarmara, strait: true), // 1.16.0
  Spot('Kepez', 40.103, 26.399, Side.guneyMarmara, strait: true), // 1.16.0
  Spot('Kabatepe', 40.201, 26.271, Side.guneyMarmara), // 1.16.0
  Spot('Kumkale', 39.981, 26.237, Side.guneyMarmara), // 1.16.0
  Spot('Güzelyalı', 40.042, 26.343, Side.guneyMarmara, strait: true), // 1.16.0
  Spot('Gökçeada', 40.201, 25.909, Side.guneyMarmara), // 1.16.0
  Spot('Bozcaada', 39.835, 26.070, Side.guneyMarmara), // 1.16.0
  Spot('Geyikli', 39.805, 26.207, Side.guneyMarmara), // 1.16.0
  Spot('Babakale', 39.480, 26.060, Side.guneyMarmara),
  Spot('Gülpınar', 39.533, 26.121, Side.guneyMarmara), // 1.16.0
  Spot('Assos', 39.485, 26.335, Side.guneyMarmara),
  Spot('Küçükkuyu', 39.540, 26.605, Side.guneyMarmara),

  // Ege: Küçükkuyu - Selçuk (İzmir)
  Spot('Ören', 39.490, 26.950, Side.ege), // 1.16.0
  Spot('Akçay', 39.580, 26.910, Side.ege),
  Spot('Altınoluk', 39.579, 26.737, Side.ege), // 1.16.0
  Spot('Cunda', 39.332, 26.660, Side.ege), // 1.16.0
  Spot('Sarımsaklı', 39.271, 26.652, Side.ege), // 1.16.0
  Spot('Ayvalık', 39.315, 26.680, Side.ege),
  Spot('Dikili', 39.070, 26.880, Side.ege),
  Spot('Çandarlı', 38.930, 26.940, Side.ege),
  Spot('Aliağa', 38.800, 26.972, Side.ege), // 1.16.0
  Spot('Yenifoça', 38.733, 26.833, Side.ege), // 1.16.0
  Spot('Foça', 38.670, 26.745, Side.ege),
  Spot('Karşıyaka', 38.445, 27.085, Side.ege, strait: true, shelter: 'Körfez'),
  Spot('İnciraltı', 38.404, 27.031, Side.ege, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Güzelbahçe', 38.360, 26.887, Side.ege, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Urla', 38.370, 26.765, Side.ege),
  Spot('Gülbahçe', 38.332, 26.645, Side.ege), // 1.16.0
  Spot('Mordoğan', 38.516, 26.625, Side.ege), // 1.16.0
  Spot('Ildırı', 38.385, 26.480, Side.ege), // 1.16.0
  Spot('Alaçatı', 38.282, 26.375, Side.ege), // 1.16.0
  Spot('Çeşme', 38.325, 26.295, Side.ege),
  Spot('Sığacık', 38.195, 26.780, Side.ege),
  Spot('Gümüldür', 38.076, 27.020, Side.ege), // 1.16.0
  Spot('Ürkmez', 38.079, 26.958, Side.ege), // 1.16.0
  Spot('Özdere', 38.016, 27.128, Side.ege), // 1.16.0
  Spot('Pamucak', 37.945, 27.270, Side.ege),

  // Güney Ege: Kuşadası - Marmaris (1.12.0)
  Spot('Kuşadası', 37.862, 27.248, Side.guneyEge),
  Spot('Güzelçamlı', 37.713, 27.228, Side.guneyEge), // 1.16.0
  Spot('Davutlar', 37.734, 27.293, Side.guneyEge), // 1.16.0
  Spot('Didim', 37.368, 27.262, Side.guneyEge),
  Spot('Akbük', 37.391, 27.434, Side.guneyEge), // 1.16.0
  Spot('Güllük', 37.238, 27.598, Side.guneyEge, strait: true, shelter: 'Körfez'),
  Spot('Turgutreis', 37.002, 27.252, Side.guneyEge),
  Spot('Gümüşlük', 37.054, 27.240, Side.guneyEge), // 1.16.0
  Spot('Akyarlar', 36.968, 27.291, Side.guneyEge), // 1.16.0
  Spot('Bitez', 37.033, 27.378, Side.guneyEge), // 1.16.0
  Spot('Yalıkavak', 37.105, 27.297, Side.guneyEge), // 1.16.0
  Spot('Türkbükü', 37.133, 27.374, Side.guneyEge), // 1.16.0
  Spot('Torba', 37.079, 27.458, Side.guneyEge), // 1.16.0
  Spot('Bodrum', 37.028, 27.428, Side.guneyEge),
  Spot('Akyaka', 37.048, 28.318, Side.guneyEge, strait: true, shelter: 'Körfez'),
  Spot('Datça', 36.718, 27.688, Side.guneyEge),
  Spot('Palamutbükü', 36.659, 27.510, Side.guneyEge), // 1.16.0
  Spot('Bozburun', 36.695, 28.043, Side.guneyEge), // 1.16.0
  Spot('Turunç', 36.774, 28.248, Side.guneyEge), // 1.16.0
  Spot('İçmeler', 36.799, 28.226, Side.guneyEge), // 1.16.0
  Spot('Marmaris', 36.842, 28.268, Side.guneyEge, strait: true, shelter: 'Koy'),

  // Akdeniz: Sarıgerme - Samandağ (1.12.0)
  Spot('İztuzu', 36.795, 28.622, Side.akdeniz), // 1.16.0
  Spot('Sarıgerme', 36.705, 28.692, Side.akdeniz),
  Spot('Göcek', 36.753, 28.946, Side.akdeniz, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('Ölüdeniz', 36.567, 29.145, Side.akdeniz), // 1.16.0
  Spot('Fethiye', 36.628, 29.098, Side.akdeniz, strait: true, shelter: 'Körfez'),
  Spot('Kalkan', 36.258, 29.412, Side.akdeniz),
  Spot('Kaş', 36.195, 29.638, Side.akdeniz),
  Spot('Demre', 36.244, 29.985, Side.akdeniz), // 1.16.0
  Spot('Finike', 36.288, 30.152, Side.akdeniz),
  Spot('Adrasan', 36.305, 30.478, Side.akdeniz), // 1.16.0
  Spot('Kemer', 36.598, 30.568, Side.akdeniz),
  Spot('Çıralı', 36.417, 30.480, Side.akdeniz), // 1.16.0
  Spot('Tekirova', 36.502, 30.527, Side.akdeniz), // 1.16.0
  Spot('Göynük', 36.660, 30.550, Side.akdeniz), // 1.16.0
  Spot('Beldibi', 36.719, 30.564, Side.akdeniz), // 1.16.0
  Spot('Konyaaltı', 36.858, 30.628, Side.akdeniz),
  Spot('Lara', 36.848, 30.838, Side.akdeniz),
  Spot('Belek', 36.863, 31.065, Side.akdeniz), // 1.16.0
  Spot('Side', 36.762, 31.392, Side.akdeniz),
  Spot('Kızılot', 36.715, 31.566, Side.akdeniz), // 1.16.0
  Spot('Avsallar', 36.624, 31.769, Side.akdeniz), // 1.16.0
  Spot('Konaklı', 36.593, 31.895, Side.akdeniz), // 1.16.0
  Spot('Alanya', 36.535, 31.998, Side.akdeniz),
  Spot('Mahmutlar', 36.495, 32.091, Side.akdeniz), // 1.16.0
  Spot('Demirtaş', 36.426, 32.193, Side.akdeniz), // 1.16.0
  Spot('Gazipaşa', 36.262, 32.302, Side.akdeniz),
  Spot('Anamur', 36.012, 32.835, Side.akdeniz),
  Spot('Bozyazı', 36.108, 32.961, Side.akdeniz), // 1.16.0
  Spot('Aydıncık', 36.144, 33.320, Side.akdeniz), // 1.16.0
  Spot('Taşucu', 36.305, 33.885, Side.akdeniz),
  Spot('Kızkalesi', 36.462, 34.142, Side.akdeniz), // 1.16.0
  Spot('Erdemli', 36.598, 34.318, Side.akdeniz),
  Spot('Kazanlı', 36.816, 34.758, Side.akdeniz), // 1.16.0
  Spot('Mezitli', 36.745, 34.523, Side.akdeniz), // 1.16.0
  Spot('Mersin', 36.775, 34.635, Side.akdeniz),
  Spot('Karataş', 36.555, 35.385, Side.akdeniz),
  Spot('Yumurtalık', 36.765, 35.792, Side.akdeniz, strait: true, shelter: 'Körfez'),
  Spot('Dörtyol', 36.839, 36.230, Side.akdeniz, strait: true, shelter: 'Körfez'), // 1.16.0
  Spot('İskenderun', 36.598, 36.175, Side.akdeniz, strait: true, shelter: 'Körfez'),
  Spot('Arsuz', 36.405, 35.882, Side.akdeniz),
  Spot('Samandağ', 36.085, 35.945, Side.akdeniz),
];


List<Spot> spotsOf(Side s) => spots.where((e) => e.side == s).toList();

/// Kayıtlı seçim → mera ("Kartal" ya da haritadan seçilen nokta "pin|enlem|boylam|en yakın mera")
Spot spotFromKey(String? v) {
  final s = v ?? '';
  if (s.startsWith('pin|')) {
    final x = s.split('|');
    final lat = x.length > 3 ? double.tryParse(x[1]) : null;
    final lon = x.length > 3 ? double.tryParse(x[2]) : null;
    // 1.13.2: "pin|enlem|boylam|en yakın mera|ad|yaka" (eski kayıtlarda ad yok)
    final near = spots.where((e) => e.name == (x.length > 3 ? x[3] : x.last));
    final yaka = x.length > 5 ? Side.values.where((e) => e.name == x[5]) : const <Side>[];
    if (lat != null && lon != null && near.isNotEmpty) {
      return Spot.pin(lat, lon, near.first, ad: x.length > 4 ? x[4] : null, side: yaka.isNotEmpty ? yaka.first : null);
    }
  }
  final m = spots.where((e) => e.name == s);
  return m.isNotEmpty ? m.first : spots[5];
}

String spotToKey(Spot s) => s.custom
    ? 'pin|${s.lat.toStringAsFixed(4)}|${s.lon.toStringAsFixed(4)}|${s.ref}'
        '${s.ogrenilmis ? '|${s.name.replaceAll('|', ' ')}|${s.side.name}' : ''}'
    : s.name;

class SeaReport {
  final double? windKmh;
  final double? gustKmh;
  final int? windDir;
  final double? waveM;
  /// Önümüzdeki 6 saatteki en yüksek dalga
  final double? waveMax6h;
  final double? airC;
  final double? seaC;
  final double? pressure;
  /// Şu anki yağış (mm) ve günün toplam yağışı (mm)
  final double? rainNow;
  final double? rainDay;
  final bool strait;
  /// Ek veriler: deniz akıntısı (km/s), dalga periyodu (sn), bulutluluk (%)
  final double? currentKmh;
  final double? wavePeriod;
  final int? cloud;

  const SeaReport(
      {this.windKmh,
      this.gustKmh,
      this.windDir,
      this.waveM,
      this.waveMax6h,
      this.airC,
      this.seaC,
      this.pressure,
      this.rainNow,
      this.rainDay,
      this.strait = false,
      this.currentKmh,
      this.wavePeriod,
      this.cloud});

  /// Hamleleri de hesaba katan etkin rüzgâr (kıyıda atışı asıl zorlayan hamlelerdir)
  double get effectiveWind {
    final w = windKmh ?? 0;
    final g = (gustKmh ?? 0) * 0.7;
    return w > g ? w : g;
  }

  /// Şimdiki ve önümüzdeki 6 saatin en yüksek dalgası (Boğaz içinde dalga verisi kullanılmaz)
  double get effectiveWave {
    if (strait) return 0;
    final a = waveM ?? 0;
    final b = waveMax6h ?? 0;
    return a > b ? a : b;
  }

  bool get rainy => (rainNow ?? 0) >= 0.5 || (rainDay ?? 0) >= 8;

  String get verdict {
    final w = effectiveWind;
    final h = effectiveWave;
    String v;
    if (w >= 40 || h >= 1.8) {
      v = 'Fırtınalı — bugün kıyıdan uzak dur';
    } else if (w >= 28 || h >= 1.0) {
      v = 'Sert — korunaklı bir kıyı seç';
    } else if (w >= 18 || h >= 0.5) {
      v = 'Uygun, biraz ağır takım tercih et';
    } else {
      v = 'Kıyıdan atış için ideal';
    }
    return rainy ? '$v · yağışlı' : v;
  }

  bool get isGood => effectiveWind < 28 && effectiveWave < 1.0 && !rainy;

  String get windFrom {
    final d = windDir;
    if (d == null) return '';
    const names = ['Yıldız', 'Poyraz', 'Gündoğusu', 'Keşişleme', 'Kıble', 'Lodos', 'Günbatısı', 'Karayel'];
    return names[((d % 360) / 45).round() % 8];
  }
}

/// Bir günün özeti (av raporu için)
class DayForecast {
  final DateTime date;
  final double? windMax;
  final double? gustMax;
  final double? rainSum;
  final double? waveMax;
  final DateTime? sunrise;
  final DateTime? sunset;
  final double? tempMax;
  final double? tempMin;
  final int? weatherCode; // WMO hava kodu (açık, bulutlu, yağmur…)
  final int? rainProb; // en yüksek yağış olasılığı %
  final int? windDir; // baskın rüzgâr yönü (derece)
  const DayForecast(
      {required this.date,
      this.windMax,
      this.gustMax,
      this.rainSum,
      this.waveMax,
      this.sunrise,
      this.sunset,
      this.tempMax,
      this.tempMin,
      this.weatherCode,
      this.rainProb,
      this.windDir});

  /// Baskın rüzgârın yerel adı (Poyraz, Lodos…)
  String get windFrom {
    final d = windDir;
    if (d == null) return '';
    const names = ['Yıldız', 'Poyraz', 'Gündoğusu', 'Keşişleme', 'Kıble', 'Lodos', 'Günbatısı', 'Karayel'];
    return names[((d % 360) / 45).round() % 8];
  }

  /// Günün etkin rüzgârı (hamle dahil)
  double? get effectiveWind {
    final w = windMax;
    final g = gustMax;
    if (w == null && g == null) return null;
    final a = w ?? 0;
    final b = (g ?? 0) * 0.7;
    return a > b ? a : b;
  }
}

/// Üç ayrı hava modelinin (ICON, GFS, ECMWF) önümüzdeki 6 saatlik rüzgâr tahmini.
/// Modeller birbirine yakınsa tahmin güvenilirdir; açılıyorsa hava değişken demektir.
class ModelConsensus {
  final Map<String, double> windMax; // model adı → 6 saatteki en yüksek rüzgâr (km/s)
  const ModelConsensus(this.windMax);

  int get count => windMax.length;
  double get mean => windMax.values.fold<double>(0, (a, b) => a + b) / (count == 0 ? 1 : count);
  double get spread {
    if (count < 2) return 0;
    final v = windMax.values;
    return v.reduce((a, b) => a > b ? a : b) - v.reduce((a, b) => a < b ? a : b);
  }

  /// "Yüksek" / "Orta" / "Düşük" güven
  String get level {
    if (count < 2) return '—';
    final sp = spread;
    if (sp <= 6 || sp <= mean * 0.25) return 'Yüksek';
    if (sp <= 12) return 'Orta';
    return 'Düşük';
  }

  static const models = {'icon_seamless': 'ICON', 'gfs_seamless': 'GFS', 'ecmwf_ifs025': 'ECMWF'};

  static ModelConsensus? fromHourly(Map hourly, {DateTime? now}) {
    final out = <String, double>{};
    models.forEach((key, label) {
      final v = SeaService.maxNextHours(hourly, 'wind_speed_10m_$key', 6, now: now);
      if (v != null) out[label] = v;
    });
    return out.isEmpty ? null : ModelConsensus(out);
  }
}

/// 1.17.0: bir saatin tahmini (saatlik av skoru şeridi için; şimdiki saatten itibaren 72 saat)
class HourForecast {
  final DateTime time;
  final double? windKmh;
  final double? gustKmh;
  final int? windDir;
  final double? rainMm;
  final double? waveM;
  final double? pressure;
  /// Önümüzdeki 6 saatteki basınç değişimi (hPa)
  final double? pressureTrend;
  final double? seaC;
  final double? currentKmh;
  final double? airC;
  /// 1.22: saatlik kar (cm) ve WMO hava kodu (sis 45/48, gök gürültüsü 95–99)
  final double? snowCm;
  final int? weatherCode;
  const HourForecast(
      {required this.time,
      this.windKmh,
      this.gustKmh,
      this.windDir,
      this.rainMm,
      this.waveM,
      this.pressure,
      this.pressureTrend,
      this.seaC,
      this.currentKmh,
      this.airC,
      this.snowCm,
      this.weatherCode});

  /// Hamle dahil etkin rüzgâr (SeaReport ile aynı kural)
  double? get effectiveWind {
    final w = windKmh, g = gustKmh;
    if (w == null && g == null) return null;
    final a = w ?? 0, b = (g ?? 0) * 0.7;
    return a > b ? a : b;
  }
}

class SpotForecast {
  final Spot spot;
  final SeaReport now;
  final List<DayForecast> days;
  final double? pressureTrend; // önümüzdeki 6 saat (hPa)
  final ModelConsensus? consensus;
  /// 1.17.0: şimdiki saatten itibaren saatlik tahmin (en çok 72 saat; alınamazsa boş)
  final List<HourForecast> hours;
  /// 1.22: bugünün 00:00'ından 7 güne saatlik seri (doğa olaylarının başlangıç–bitiş saatleri için)
  final List<HourForecast> tumSaatler;
  const SpotForecast(
      {required this.spot,
      required this.now,
      this.days = const [],
      this.pressureTrend,
      this.consensus,
      this.hours = const [],
      this.tumSaatler = const []});
}

class SeaService {
  static double? _n(dynamic v) => v is num ? v.toDouble() : null;

  static dynamic _at(dynamic list, int i) =>
      (list is List && i < list.length) ? list[i] : null;

  /// Saatlik seride şimdiki saatten itibaren [hours] saatin en büyük değeri
  static double? maxNextHours(Map hourly, String key, int hours, {DateTime? now}) {
    final times = (hourly['time'] as List?) ?? const [];
    final vals = (hourly[key] as List?) ?? const [];
    final t0 = now ?? DateTime.now();
    final start = DateTime(t0.year, t0.month, t0.day, t0.hour);
    double? best;
    for (var i = 0; i < times.length && i < vals.length; i++) {
      final t = DateTime.tryParse('${times[i]}');
      if (t == null || t.isBefore(start) || !t.isBefore(start.add(Duration(hours: hours)))) continue;
      final v = _n(vals[i]);
      if (v != null && (best == null || v > best)) best = v;
    }
    return best;
  }

  /// Bir yakadaki tüm noktaları tek istekte getirir (şimdiki durum).
  static Future<List<SpotForecast>> fetchSide(Side side) => fetchSpots(spotsOf(side));

  /// 1.14.0: verilen noktaların (hazır meralar + nokta meralar) şimdiki durumu tek istekte.
  /// Nokta meralarda hava ve deniz verisi iğnenin kendi koordinatından alınır.
  static Future<List<SpotForecast>> fetchSpots(List<Spot> list) async {
    if (list.isEmpty) return const [];
    final lat = list.map((e) => e.lat).join(',');
    final lon = list.map((e) => e.lon).join(',');
    final wx = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat,
      'longitude': lon,
      'current': 'temperature_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,precipitation',
      'daily': 'precipitation_sum',
      'forecast_days': '1',
      'wind_speed_unit': 'kmh',
      'timezone': 'Europe/Istanbul',
    });
    final mr = Uri.https('marine-api.open-meteo.com', '/v1/marine', {
      'latitude': lat,
      'longitude': lon,
      'current': 'wave_height,sea_surface_temperature',
      'hourly': 'wave_height',
      'forecast_days': '2',
      'timezone': 'Europe/Istanbul',
    });
    final res = await Future.wait([
      Cevrimdisi.get(wx),
      Cevrimdisi.get(mr).catchError((_) => http.Response('[]', 200)),
    ]);
    dynamic w = jsonDecode(res[0].body);
    dynamic m;
    try {
      m = jsonDecode(res[1].body);
    } catch (_) {
      m = [];
    }
    // Tek nokta olursa API liste yerine nesne döner
    if (w is Map) w = [w];
    if (m is Map) m = [m];
    final out = <SpotForecast>[];
    for (var i = 0; i < list.length; i++) {
      final wi = (_at(w, i) as Map?) ?? const {};
      final mi = (_at(m, i) as Map?) ?? const {};
      final wc = (wi['current'] ?? {}) as Map;
      final mc = (mi['current'] ?? {}) as Map;
      final daily = (wi['daily'] ?? {}) as Map;
      out.add(SpotForecast(
        spot: list[i],
        now: SeaReport(
          windKmh: _n(wc['wind_speed_10m']),
          gustKmh: _n(wc['wind_gusts_10m']),
          windDir: _n(wc['wind_direction_10m'])?.round(),
          airC: _n(wc['temperature_2m']),
          pressure: _n(wc['pressure_msl']),
          rainNow: _n(wc['precipitation']),
          rainDay: _n(_at(daily['precipitation_sum'], 0)),
          waveM: list[i].strait ? null : _n(mc['wave_height']),
          waveMax6h: list[i].strait ? null : maxNextHours((mi['hourly'] ?? {}) as Map, 'wave_height', 6),
          seaC: _n(mc['sea_surface_temperature']),
          strait: list[i].strait,
        ),
      ));
    }
    return out;
  }

  /// Tek nokta için 7 günlük tahmin + basınç eğilimi (av raporu)
  static Future<SpotForecast> fetchWeek(Spot s) async {
    final wx = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '${s.lat}',
      'longitude': '${s.lon}',
      'current':
          'temperature_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,precipitation,cloud_cover',
      'hourly': 'pressure_msl,wind_speed_10m,wind_gusts_10m,wind_direction_10m,precipitation,temperature_2m,snowfall,weather_code',
      'daily': 'wind_speed_10m_max,wind_gusts_10m_max,precipitation_sum,sunrise,sunset,temperature_2m_max,temperature_2m_min,'
          'weather_code,precipitation_probability_max,wind_direction_10m_dominant',
      'forecast_days': '7',
      'wind_speed_unit': 'kmh',
      'timezone': 'Europe/Istanbul',
    });
    // 1.13.2: haritadan seçilen noktada deniz verisi önce iğnenin kendi yerinden istenir
    Uri deniz(double la, double lo) => Uri.https('marine-api.open-meteo.com', '/v1/marine', {
      'latitude': '$la',
      'longitude': '$lo',
      'current': 'wave_height,sea_surface_temperature,wave_period,ocean_current_velocity',
      'hourly': 'wave_height,sea_surface_temperature,ocean_current_velocity',
      'daily': 'wave_height_max',
      'forecast_days': '7',
      'timezone': 'Europe/Istanbul',
    });
    final mr = Uri.https('marine-api.open-meteo.com', '/v1/marine', {
      'latitude': '${s.custom ? s.lat : (s.seaLat ?? s.lat)}',
      'longitude': '${s.custom ? s.lon : (s.seaLon ?? s.lon)}',
      'current': 'wave_height,sea_surface_temperature,wave_period,ocean_current_velocity',
      'hourly': 'wave_height,sea_surface_temperature,ocean_current_velocity',
      'daily': 'wave_height_max',
      'forecast_days': '7',
      'timezone': 'Europe/Istanbul',
    });
    // Üç modelin rüzgâr tahmini (karşılaştırma için; alınamazsa rapor yine çıkar)
    final ens = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': '${s.lat}',
      'longitude': '${s.lon}',
      'hourly': 'wind_speed_10m',
      'models': ModelConsensus.models.keys.join(','),
      'forecast_days': '2',
      'wind_speed_unit': 'kmh',
      'timezone': 'Europe/Istanbul',
    });
    final res = await Future.wait([
      Cevrimdisi.get(wx),
      Cevrimdisi.get(mr).catchError((_) => http.Response('{}', 200)),
      Cevrimdisi.get(ens).catchError((_) => http.Response('{}', 200)),
    ]);
    ModelConsensus? consensus;
    try {
      final e = jsonDecode(res[2].body);
      if (e is Map && e['hourly'] is Map) consensus = ModelConsensus.fromHourly(e['hourly'] as Map);
    } catch (_) {}
    final w = jsonDecode(res[0].body) as Map<String, dynamic>;
    Map<String, dynamic> m = {};
    try {
      m = jsonDecode(res[1].body) as Map<String, dynamic>;
    } catch (_) {}
    // İğne karada kaldıysa (deniz verisi boş) en yakın kayıtlı meranın denizine düş
    if (s.custom && s.seaLat != null && ((m['current'] ?? const {}) as Map)['wave_height'] == null) {
      try {
        m = jsonDecode((await Cevrimdisi.get(deniz(s.seaLat!, s.seaLon!))).body) as Map<String, dynamic>;
      } catch (_) {}
    }
    final wc = (w['current'] ?? {}) as Map;
    final mc = (m['current'] ?? {}) as Map;
    final d = (w['daily'] ?? {}) as Map;
    final md = (m['daily'] ?? {}) as Map;

    // Basınç eğilimi: şimdiki saat ile 6 saat sonrası.
    // Deniz seviyesine indirgenmiş basınç (pressure_msl) kullanılır: değer noktanın yüksekliğinden
    // etkilenmez ve basınç yorumundaki hPa aralıklarıyla (1005 / 1018) doğrudan karşılaştırılabilir.
    double? trend;
    final hourly = (w['hourly'] ?? {}) as Map;
    final times = (hourly['time'] as List?) ?? const [];
    final press = (hourly['pressure_msl'] as List?) ?? const [];
    final nowKey = DateTime.now();
    for (var i = 0; i < times.length && i + 6 < press.length; i++) {
      final t = DateTime.tryParse('${times[i]}');
      if (t != null && !t.isBefore(DateTime(nowKey.year, nowKey.month, nowKey.day, nowKey.hour))) {
        final a = _n(press[i]);
        final b = _n(press[i + 6]);
        if (a != null && b != null) trend = b - a;
        break;
      }
    }

    final days = <DayForecast>[];
    final dt = (d['time'] as List?) ?? const [];
    for (var i = 0; i < dt.length; i++) {
      final date = DateTime.tryParse('${dt[i]}');
      if (date == null) continue;
      days.add(DayForecast(
        date: date,
        windMax: _n(_at(d['wind_speed_10m_max'], i)),
        gustMax: _n(_at(d['wind_gusts_10m_max'], i)),
        rainSum: _n(_at(d['precipitation_sum'], i)),
        waveMax: s.strait ? null : _n(_at(md['wave_height_max'], i)),
        sunrise: DateTime.tryParse('${_at(d['sunrise'], i)}'),
        sunset: DateTime.tryParse('${_at(d['sunset'], i)}'),
        tempMax: _n(_at(d['temperature_2m_max'], i)),
        tempMin: _n(_at(d['temperature_2m_min'], i)),
        weatherCode: _n(_at(d['weather_code'], i))?.round(),
        rainProb: _n(_at(d['precipitation_probability_max'], i))?.round(),
        windDir: _n(_at(d['wind_direction_10m_dominant'], i))?.round(),
      ));
    }
    // 1.17.0: saatlik seri (şimdiki saatten 72 saat). Deniz serisi saat anahtarıyla eşlenir.
    // 1.22: tüm seri (bugün 00:00'dan) doğa olayları için tutulur; saatlik kart şimdiki saatten 72 saati kullanır
    final hours = <HourForecast>[];
    final tum = <HourForecast>[];
    try {
      final mh = (m['hourly'] ?? const {}) as Map;
      final mt = (mh['time'] as List?) ?? const [];
      final denizSaat = <String, int>{for (var i = 0; i < mt.length; i++) '${mt[i]}': i};
      final bas = DateTime(nowKey.year, nowKey.month, nowKey.day, nowKey.hour);
      for (var i = 0; i < times.length; i++) {
        final t = DateTime.tryParse('${times[i]}');
        if (t == null) continue;
        final j = denizSaat['${times[i]}'];
        final pa = _n(_at(press, i)), pb = _n(_at(press, i + 6));
        tum.add(HourForecast(
          time: t,
          windKmh: _n(_at(hourly['wind_speed_10m'], i)),
          gustKmh: _n(_at(hourly['wind_gusts_10m'], i)),
          windDir: _n(_at(hourly['wind_direction_10m'], i))?.round(),
          rainMm: _n(_at(hourly['precipitation'], i)),
          airC: _n(_at(hourly['temperature_2m'], i)),
          pressure: pa,
          pressureTrend: (pa != null && pb != null) ? pb - pa : null,
          waveM: (s.strait || j == null) ? null : _n(_at(mh['wave_height'], j)),
          seaC: j == null ? null : _n(_at(mh['sea_surface_temperature'], j)),
          currentKmh: j == null ? null : _n(_at(mh['ocean_current_velocity'], j)),
          snowCm: _n(_at(hourly['snowfall'], i)),
          weatherCode: _n(_at(hourly['weather_code'], i))?.round(),
        ));
        if (!t.isBefore(bas) && hours.length < 72) hours.add(tum.last);
      }
    } catch (_) {}
    return SpotForecast(
      hours: hours,
      tumSaatler: tum,
      spot: s,
      now: SeaReport(
        windKmh: _n(wc['wind_speed_10m']),
        gustKmh: _n(wc['wind_gusts_10m']),
        windDir: _n(wc['wind_direction_10m'])?.round(),
        airC: _n(wc['temperature_2m']),
        pressure: _n(wc['pressure_msl']),
        rainNow: _n(wc['precipitation']),
        rainDay: days.isNotEmpty ? days.first.rainSum : null,
        waveM: s.strait ? null : _n(mc['wave_height']),
        waveMax6h: s.strait ? null : maxNextHours((m['hourly'] ?? {}) as Map, 'wave_height', 6),
        seaC: _n(mc['sea_surface_temperature']),
        strait: s.strait,
        currentKmh: _n(mc['ocean_current_velocity']),
        wavePeriod: s.strait ? null : _n(mc['wave_period']),
        cloud: _n(wc['cloud_cover'])?.round(),
      ),
      days: days,
      pressureTrend: trend,
      consensus: consensus,
    );
  }
}
