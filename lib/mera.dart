import 'dart:convert';

import 'package:flutter/material.dart';

import 'cevrimdisi.dart';
import 'app_state.dart';
import 'balik_rehberi.dart' show kiyiYonu;
import 'config.dart';
import 'sea.dart';
import 'overlays.dart';
import 'theme.dart';
import 'web_page_screen.dart';

/// Bir meranın kıyıdan açığa kesit bilgisi.
/// Derinlikler EMODnet Bathymetry modelinden alınan TAHMİNİ değerlerdir;
/// dip yapısı ve notlar yönetim panelinden elle girilir.
class MeraInfo {
  /// (kıyıdan mesafe m, derinlik m)
  final List<MapEntry<int, double>> profile;
  final String dip; // ör. "Kaya → çakıl → kum"
  final String note; // balıkçılık notu
  final String source;

  const MeraInfo({this.profile = const [], this.dip = '', this.note = '', this.source = ''});

  bool get isEmpty => profile.isEmpty && dip.isEmpty && note.isEmpty;

  factory MeraInfo.fromJson(Map<String, dynamic> j) {
    final p = <MapEntry<int, double>>[];
    for (final e in (j['d'] as List? ?? const [])) {
      if (e is List && e.length >= 2 && e[0] is num && e[1] is num) {
        p.add(MapEntry((e[0] as num).round(), (e[1] as num).toDouble()));
      }
    }
    return MeraInfo(
      profile: p,
      dip: (j['dip'] ?? '').toString().trim(),
      note: (j['not'] ?? '').toString().trim(),
      source: (j['kaynak'] ?? '').toString().trim(),
    );
  }

  /// Sarı kutudaki kısa özet
  String get summary {
    final parts = <String>[];
    if (dip.isNotEmpty) parts.add(dip.length > 18 ? '${dip.substring(0, 17)}…' : dip);
    if (profile.isNotEmpty) {
      final e = profile.length > 1 ? profile[profile.length - 1] : profile.first;
      parts.add('${e.key} m: ~${e.value.round()} m');
    }
    return parts.join(' · ');
  }
}

class MeraService {
  static Map<String, MeraInfo>? _cache;
  static Future<Map<String, MeraInfo>>? _loading;

  static Future<Map<String, MeraInfo>> load() {
    if (_cache != null) return Future.value(_cache);
    return _loading ??= _fetch();
  }

  static Future<Map<String, MeraInfo>> _fetch() async {
    try {
      final uri = Uri.parse(AppConfig.apiUrl).replace(queryParameters: {'a': 'mera'});
      final r = await Cevrimdisi.get(uri);
      final out = <String, MeraInfo>{};
      if (r.statusCode == 200) {
        final j = jsonDecode(utf8.decode(r.bodyBytes));
        final m = (j is Map && j['spots'] is Map) ? j['spots'] as Map : const {};
        m.forEach((k, v) {
          if (v is Map<String, dynamic>) out[k.toString()] = MeraInfo.fromJson(v);
        });
      }
      _cache = out;
      return out;
    } catch (_) {
      _loading = null; // bir sonraki denemede yeniden dene
      return const {};
    }
  }

  /// Yüklendiyse hemen (beklemeden) meranın kesiti
  static MeraInfo? hazir(Spot s) => s.custom ? (_nokta[spotToKey(s)] ?? _cache?[s.key]) : _cache?[s.key];

  /// 1.17.0: haritadan seçilen noktanın KENDİ kesiti (sunucu: mobil-kesit.php, EMODnet). Alınamazsa en yakın meranınki.
  static final Map<String, MeraInfo> _nokta = {};

  static Future<MeraInfo?> of(Spot s) async {
    if (s.custom) {
      final n = await _noktaKesit(s);
      if (n != null) return n;
    }
    final m = await load();
    final i = m[s.key];
    if (i == null || i.isEmpty) {
      // 1.17.1: kesiti henüz hazırlanmamış meralar (ör. Uzunkum, Cebeci) için noktanın kendi kesiti
      return _noktaKesit(s);
    }
    return i;
  }

  static Future<MeraInfo?> _noktaKesit(Spot s) async {
    final k = spotToKey(s);
    final c = _nokta[k];
    if (c != null) return c;
    try {
      final yon = kiyiYonu(Spot(s.key, s.lat, s.lon, s.side));
      final uri = Uri.parse('${AppConfig.siteUrl}mobil-kesit.php').replace(queryParameters: {
        'lat': s.lat.toStringAsFixed(4),
        'lon': s.lon.toStringAsFixed(4),
        if (yon != null) 'yon': '${yon.round()}',
      });
      final r = await Cevrimdisi.get(uri).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is! Map<String, dynamic> || j['ok'] != true) return null;
      final i = MeraInfo.fromJson(j);
      if (i.isEmpty) return null;
      // Bilinen meranın dip yapısı ve notu (yakın noktada büyük ölçüde geçerli) korunur
      final yakin = (await load())[s.key];
      final birlesik = MeraInfo(
        profile: i.profile,
        dip: yakin?.dip.isNotEmpty == true ? '${yakin!.dip} (en yakın mera ${s.key})' : i.dip,
        note: i.note,
        source: i.source,
      );
      _nokta[k] = birlesik;
      return birlesik;
    } catch (_) {
      return null;
    }
  }
}

void openLogin(BuildContext context, {bool register = false}) {
  Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WebPageScreen(
          title: register ? 'Üye ol' : 'Giriş yap',
          route: register ? 'account/register' : 'account/login',
          homeAfterLogin: true)));
}

/// Üye girişi gerektiren bölümleri sarar. Giriş yapılmamışsa tanıtım ve giriş/üyelik düğmeleri gösterir.
class MemberGate extends StatelessWidget {
  final Widget child;
  final String title;
  final String message;
  const MemberGate({
    super.key,
    required this.child,
    this.title = 'Tüm mera bilgileri üyelere özel',
    this.message = 'Ücretsiz üye ol; av verimliliği, en verimli saatler, 7 günlük tahmin, '
        'kıyı derinlik ve dip yapısı bilgileri ile Karadeniz, Marmara, Trakya ve Ege meralarına eriş.',
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: memberNotifier,
      builder: (context, member, _) => member ? child : _locked(context),
    );
  }

  Widget _locked(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: Tide.derin, borderRadius: BorderRadius.circular(20)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: Tide.turuncu, shape: BoxShape.circle),
                child: const Icon(Icons.lock_outline, color: Colors.white, size: 28),
              ),
              const SizedBox(height: 14),
              Text(title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFBFD6D1), fontSize: 14, height: 1.4)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
                    onPressed: () => openLogin(context),
                    child: const Text('Giriş yap'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70)),
                    onPressed: () => openLogin(context, register: true),
                    child: const Text('Ücretsiz üye ol'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      );
}

/// 1.20.0: Keşfet'te mera kartının yerine üye olmayana gösterilen kısa davet (mera verisi yüklenmez)
class UyeDavetKarti extends StatelessWidget {
  final String baslik;
  final String metin;
  const UyeDavetKarti({
    super.key,
    this.baslik = 'Mera bilgileri üyelere özel',
    this.metin = 'Deniz durumu, en verimli saatler, kıyı derinliği ve KıyıdanPaylaş için ücretsiz üye ol.',
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Tide.derin, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Tide.turuncu, shape: BoxShape.circle),
                child: const Icon(Icons.lock_outline, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(baslik,
                    style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(metin, style: const TextStyle(color: Color(0xFFBFD6D1), fontSize: 13.5, height: 1.4)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
                  onPressed: () => openLogin(context),
                  child: const Text('Giriş yap'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70)),
                  onPressed: () => openLogin(context, register: true),
                  child: const Text('Ücretsiz üye ol'),
                ),
              ),
            ]),
          ]),
        ),
      );
}

/// Kilitli bir bölgeye dokunulduğunda kısa davet
void showMemberPrompt(BuildContext context, String what) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      child: Stack(children: [
        MemberGate(
          title: '$what üyelere özel',
          child: const SizedBox.shrink(),
        ),
        Positioned(
          top: 22,
          right: 26,
          child: CloseX(onTap: () => Navigator.of(ctx).pop(), color: Colors.white, background: const Color(0x33FFFFFF)),
        ),
      ]),
    ),
  );
}

void showMeraSheet(BuildContext context, Spot spot, MeraInfo info) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Tide.derin,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
                width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Text('${spot.name} · kıyıdan açığa kesit',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            CloseX(onTap: () => Navigator.of(ctx).pop(), color: Colors.white, background: const Color(0x33FFFFFF)),
          ]),
          const SizedBox(height: 4),
          Text(spot.side.label, style: const TextStyle(color: Color(0xFF9FC4BD), fontSize: 13)),
          const SizedBox(height: 14),
          if (info.profile.isNotEmpty) ...[
            for (final e in info.profile)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(
                      width: 110,
                      child: Text('Kıyıdan ${e.key} m',
                          style: const TextStyle(color: Color(0xFFBFD6D1), fontSize: 14))),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (e.value / 30).clamp(0.05, 1.0),
                        minHeight: 8,
                        color: const Color(0xFF4FC3F7),
                        backgroundColor: const Color(0xFF0A2F36),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('~${e.value.toStringAsFixed(e.value < 10 ? 1 : 0)} m',
                      style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
                ]),
              ),
            const SizedBox(height: 10),
          ],
          if (info.dip.isNotEmpty) _row(Icons.layers_outlined, 'Dip yapısı', info.dip),
          if (info.note.isNotEmpty) _row(Icons.set_meal_outlined, 'Balıkçılık notu', info.note),
          const SizedBox(height: 8),
          Text(
            'Derinlikler tahminidir; kıyıya yakın kaya ve dolgu topukları modelde görünmeyebilir.',
            style: const TextStyle(color: Color(0xFF8FB0AA), fontSize: 11.5, height: 1.35),
          ),
        ]),
      ),
    ),
  );
}

Widget _row(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: Tide.turuncu, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(color: Color(0xFF9FC4BD), fontSize: 12)),
            const SizedBox(height: 2),
            Text(text, style: const TextStyle(color: Colors.white, fontSize: 14.5, height: 1.35)),
          ]),
        ),
      ]),
    );
