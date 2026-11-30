import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catches.dart';
import 'config.dart';
import 'harita_secici.dart';
import 'hata.dart';
import 'meraya.dart';
import 'profil.dart';
import 'sea_card.dart';
import 'share.dart';
import 'theme.dart';
import 'topluluk_api.dart';

/// 1.19.0: Üye etkinlikleri (balıkçı buluşması). Sunucu: kiyidanav.com/mobil-etkinlik.php
/// Etkinliği yalnız tam profilli üye açar (ad soyad, profil fotoğrafı, e-posta). Katılım "Geliyorum / Gelmiyorum";
/// geliyorum diyen etkinlik grubuna eklenir. Bitişten 24 saat sonra etkinlik "Geçmiş"e düşer ve yalnız yöneticiler düzenler.
class EtkinlikApi {
  static Uri _uri(Map<String, String> q) => Uri.parse('${AppConfig.siteUrl}mobil-etkinlik.php').replace(queryParameters: q);

  static Map<String, dynamic> _coz(http.Response r) {
    Object? j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      throw ToplulukHata('Sunucu beklenmeyen bir yanıt verdi (kod ${r.statusCode}).');
    }
    if (j is Map && j['ok'] == true) return Map<String, dynamic>.from(j);
    final giris = j is Map && j['giris'] == true;
    if (giris) CatchService.saveToken(null);
    throw ToplulukHata(j is Map ? '${j['error'] ?? 'İstek tamamlanamadı.'}' : 'İstek tamamlanamadı.', giris: giris);
  }

  static Future<Map<String, String>> _baslik() async {
    final t = await CatchService.token();
    return {'Accept': 'application/json', if (t != null) 'X-Av-Anahtar': t};
  }

  static Future<Map<String, dynamic>> al(String a, [Map<String, String> q = const {}]) async {
    try {
      return _coz(await http.get(_uri({'a': a, ...q}), headers: await _baslik()).timeout(const Duration(seconds: 15)));
    } on TimeoutException {
      throw const ToplulukHata('Bağlantı çok yavaş. Tekrar dene.');
    } on SocketException {
      throw const ToplulukHata('İnternet bağlantısı yok.');
    } on http.ClientException {
      throw const ToplulukHata('Sunucuya ulaşılamadı.');
    }
  }

  static Future<Map<String, dynamic>> gonder(String a, Map<String, String> alanlar, {List<String> fotolar = const []}) async {
    try {
      final req = http.MultipartRequest('POST', _uri({'a': a}))
        ..headers.addAll(await _baslik())
        ..fields.addAll(alanlar);
      for (var i = 0; i < fotolar.length; i++) {
        req.files.add(await http.MultipartFile.fromPath('foto[$i]', fotolar[i]));
      }
      return _coz(await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 90))));
    } on TimeoutException {
      throw const ToplulukHata('Gönderim çok uzun sürdü. Tekrar dene.');
    } on SocketException {
      throw const ToplulukHata('İnternet bağlantısı yok.');
    } on http.ClientException {
      throw const ToplulukHata('Sunucuya ulaşılamadı.');
    }
  }
}

class Etkinlik {
  final int id, kontenjan, gelen, gelmeyen;
  final String mera, ulasim, gun, bas, bit, aciklama, sahipAd, sahipAvatar, cevabim, paylasim, igLink, rolum;
  final double? lat, lon;
  final List<String> stil;
  final bool aktif, sahibim, yonetici, duzenleyebilir, grupKapali, grupVar;
  final List<({int id, String url})> fotolar;
  final List<({int id, String ad})> katilimcilar;
  const Etkinlik({
    required this.id,
    required this.mera,
    this.lat,
    this.lon,
    required this.ulasim,
    required this.stil,
    required this.gun,
    required this.bas,
    required this.bit,
    required this.kontenjan,
    this.aciklama = '',
    this.sahipAd = '',
    this.sahipAvatar = '',
    this.gelen = 0,
    this.gelmeyen = 0,
    this.cevabim = '',
    this.aktif = true,
    this.sahibim = false,
    this.yonetici = false,
    this.duzenleyebilir = false,
    this.grupKapali = false,
    this.grupVar = true,
    this.paylasim = '',
    this.igLink = '',
    this.rolum = '',
    this.fotolar = const [],
    this.katilimcilar = const [],
  });

  factory Etkinlik.json(Map j) {
    final s = (j['sahip'] as Map?) ?? const {};
    return Etkinlik(
      id: tInt(j['id']),
      mera: '${j['mera'] ?? ''}',
      lat: tDoubleN(j['lat']),
      lon: tDoubleN(j['lon']),
      ulasim: '${j['ulasim'] ?? ''}',
      stil: [for (final x in (j['stil'] as List? ?? const [])) '$x'],
      gun: '${j['gun'] ?? ''}',
      bas: '${j['bas'] ?? ''}',
      bit: '${j['bit'] ?? ''}',
      kontenjan: tInt(j['kontenjan']),
      aciklama: '${j['aciklama'] ?? ''}',
      sahipAd: '${s['ad'] ?? ''}',
      sahipAvatar: '${s['avatar'] ?? ''}',
      gelen: tInt(j['gelen']),
      gelmeyen: tInt(j['gelmeyen']),
      cevabim: '${j['cevabim'] ?? ''}',
      aktif: j['aktif'] == true,
      sahibim: j['sahibim'] == true,
      yonetici: j['yonetici'] == true,
      duzenleyebilir: j['duzenleyebilir'] == true,
      grupKapali: j['grup_kapali'] == true,
      grupVar: j['grup_var'] != false,
      paylasim: '${j['paylasim'] ?? ''}',
      igLink: '${j['ig_link'] ?? ''}',
      rolum: '${j['rolum'] ?? ''}',
      fotolar: [for (final f in (j['fotolar'] as List? ?? const [])) if (f is Map) (id: tInt(f['id']), url: '${f['url']}')],
      katilimcilar: [for (final k in (j['katilimcilar'] as List? ?? const [])) if (k is Map) (id: tInt(k['id']), ad: '${k['ad']}')],
    );
  }

  DateTime? get baslangic => DateTime.tryParse('$gun $bas:00');
  bool get basladi => (baslangic ?? DateTime(2100)).isBefore(DateTime.now());
  bool get dolu => gelen >= kontenjan;
  String get tarihYazi => etkinlikTarih(gun);
  String get saatYazi => '$bas–$bit';
}

/// Etkinlik paylaşım metni: ayrıntılar ve katılım üyelere özel (uygulamada üye girişiyle)
String etkinlikPaylasimMetni(Etkinlik e) => [
      '🎣 Balıkçı buluşması: ${e.mera}',
      '📅 ${e.tarihYazi} · ${e.saatYazi}',
      '🎯 ${e.stil.join(', ')} · ${e.ulasim}',
      '👥 ${e.gelen}/${e.kontenjan} kişi${e.dolu ? ' (dolu)' : ''}',
      '',
      'Katılmak için KıyıdanAv uygulamasında üye girişi yap › Mera Bilgisi › Balıkçı buluşmaları.',
      'https://kiyidanav.com/uygulama/?k=etkinlik',
    ].join(String.fromCharCode(10));

const _aylar = ['', 'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
const _gunler = ['', 'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
String etkinlikTarih(String gun) {
  final t = DateTime.tryParse(gun);
  if (t == null) return gun;
  return '${t.day} ${_aylar[t.month]} ${_gunler[t.weekday]}';
}

String _iki(int n) => n.toString().padLeft(2, '0');
String _gunMetni(DateTime d) => '${d.year}-${_iki(d.month)}-${_iki(d.day)}';
String _saatMetni(TimeOfDay t) => '${_iki(t.hour)}:${_iki(t.minute)}';

// ============================================================ Mera Bilgisi kartı
/// "Raporu paylaş" satırının hemen altı: yaklaşan etkinlikler + Etkinlik oluştur
class EtkinlikKarti extends StatefulWidget {
  const EtkinlikKarti({super.key});
  @override
  State<EtkinlikKarti> createState() => _EtkinlikKartiState();
}

class _EtkinlikKartiState extends State<EtkinlikKarti> {
  List<Etkinlik>? _aktif;
  int _okunmamis = 0;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    if (await CatchService.token() == null) {
      if (mounted) setState(() => _aktif = const []);
      return;
    }
    try {
      final j = await EtkinlikApi.al('liste');
      final o = await EtkinlikApi.al('okunmamis').catchError((_) => <String, dynamic>{'sayi': 0});
      if (!mounted) return;
      setState(() {
        _aktif = [for (final e in (j['aktif'] as List? ?? const [])) if (e is Map) Etkinlik.json(e)];
        _okunmamis = tInt(o['sayi']);
      });
    } catch (_) {
      if (mounted) setState(() => _aktif = const []);
    }
  }

  Future<void> _ac(Widget ekran) async {
    if (!await Topluluk.uyeHazir(context, 'Etkinlikler') || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ekran));
    _yukle();
  }

  @override
  Widget build(BuildContext context) {
    final l = _aktif ?? const <Etkinlik>[];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF8A3A0F), Tide.turuncu], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.groups_2, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Balıkçı buluşmaları', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
                Text('Etkinlik aç, birlikte avlanın', style: TextStyle(fontSize: 12.5, color: Color(0xFFFFE3D3))),
              ]),
            ),
            if (_okunmamis > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Text('$_okunmamis yeni mesaj',
                    style: const TextStyle(color: Tide.turuncu, fontWeight: FontWeight.w800, fontSize: 12)),
              ),
          ]),
          const SizedBox(height: 10),
          if (_aktif == null)
            const LinearProgressIndicator(minHeight: 2, color: Colors.white, backgroundColor: Color(0x33FFFFFF))
          else if (l.isEmpty)
            const Text('Şu an aktif etkinlik yok. İlk buluşmayı sen aç.', style: TextStyle(color: Colors.white, fontSize: 13.5))
          else
            for (final e in l.take(2))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _ac(EtkinlikDetayEkrani(id: e.id)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.mera,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w800, color: Tide.zeytinKoyu)),
                            Text('${e.tarihYazi} · ${e.saatYazi} · ${e.stil.join(', ')}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B6A5E))),
                          ]),
                        ),
                        _KisiRozeti(e: e),
                      ]),
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Tide.turuncu, minimumSize: const Size(0, 42)),
                onPressed: () => _ac(const EtkinlikFormEkrani()),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Etkinlik oluştur', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70), minimumSize: const Size(0, 42)),
                onPressed: () => _ac(const EtkinliklerEkrani()),
                child: Text(l.length > 2 ? 'Tümü (${l.length})' : 'Tüm etkinlikler', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _KisiRozeti extends StatelessWidget {
  final Etkinlik e;
  const _KisiRozeti({required this.e});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: e.dolu ? const Color(0xFFFDE2DF) : const Color(0xFFE5F2E7), borderRadius: BorderRadius.circular(10)),
        child: Text(e.dolu ? 'Dolu' : '${e.gelen}/${e.kontenjan}',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: e.dolu ? Tide.mercan : Tide.yosun)),
      );
}

// ============================================================ liste
class EtkinliklerEkrani extends StatefulWidget {
  const EtkinliklerEkrani({super.key});
  @override
  State<EtkinliklerEkrani> createState() => _EtkinliklerEkraniState();
}

class _EtkinliklerEkraniState extends State<EtkinliklerEkrani> {
  Future<Map<String, dynamic>>? _f;
  @override
  void initState() {
    super.initState();
    _f = EtkinlikApi.al('liste');
  }

  Future<void> _ac(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    setState(() => _f = EtkinlikApi.al('liste'));
  }

  Widget _liste(List<Etkinlik> l, String bos) => l.isEmpty
      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(bos, textAlign: TextAlign.center)))
      : RefreshIndicator(
          onRefresh: () async => setState(() => _f = EtkinlikApi.al('liste')),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
            itemCount: l.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _EtkinlikSatiri(e: l[i], onTap: () => _ac(EtkinlikDetayEkrani(id: l[i].id))),
          ),
        );

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Etkinlikler'),
            bottom: const TabBar(tabs: [Tab(text: 'Aktif'), Tab(text: 'Geçmiş etkinlikler')]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: Tide.turuncu,
            foregroundColor: Colors.white,
            onPressed: () => _ac(const EtkinlikFormEkrani()),
            icon: const Icon(Icons.add),
            label: const Text('Etkinlik oluştur', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          body: FutureBuilder<Map<String, dynamic>>(
            future: _f,
            builder: (_, s) {
              if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${s.error}', textAlign: TextAlign.center)));
              if (!s.hasData) return const Center(child: CircularProgressIndicator(color: Tide.turuncu));
              final ak = [for (final e in (s.data!['aktif'] as List? ?? const [])) if (e is Map) Etkinlik.json(e)];
              final ge = [for (final e in (s.data!['gecmis'] as List? ?? const [])) if (e is Map) Etkinlik.json(e)];
              return TabBarView(children: [
                _liste(ak, 'Şu an aktif etkinlik yok.\n"Etkinlik oluştur" ile ilk buluşmayı aç.'),
                _liste(ge, 'Henüz geçmiş etkinlik yok.'),
              ]);
            },
          ),
        ),
      );
}

class _EtkinlikSatiri extends StatelessWidget {
  final Etkinlik e;
  final VoidCallback onTap;
  const _EtkinlikSatiri({required this.e, required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE6E2D6))),
            child: Row(children: [
              if (e.fotolar.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(e.fotolar.first.url, width: 58, height: 58, fit: BoxFit.cover),
                )
              else
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(color: const Color(0xFFFFE3D3), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.event, color: Tide.turuncu),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.mera, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Tide.zeytinKoyu)),
                  const SizedBox(height: 2),
                  Text('${e.tarihYazi} · ${e.saatYazi}', style: const TextStyle(fontSize: 13)),
                  Text('${e.stil.join(', ')} · ${e.sahipAd}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Color(0xFF77766A))),
                  if (e.cevabim == 'geliyorum')
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('✓ Geliyorsun', style: TextStyle(color: Tide.yosun, fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ),
                ]),
              ),
              _KisiRozeti(e: e),
            ]),
          ),
        ),
      );
}

// ============================================================ detay
class EtkinlikDetayEkrani extends StatefulWidget {
  final int id;
  const EtkinlikDetayEkrani({super.key, required this.id});
  @override
  State<EtkinlikDetayEkrani> createState() => _EtkinlikDetayEkraniState();
}

class _EtkinlikDetayEkraniState extends State<EtkinlikDetayEkrani> {
  Etkinlik? _e;
  String? _hata;
  bool _mesgul = false;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  Future<void> _yukle() async {
    try {
      final j = await EtkinlikApi.al('detay', {'id': '${widget.id}'});
      if (mounted) setState(() => _e = Etkinlik.json(j['etkinlik'] as Map));
    } catch (e) {
      if (mounted) setState(() => _hata = '$e');
    }
  }

  Future<void> _islem(Future<Map<String, dynamic>> Function() f, {String? tamam}) async {
    if (_mesgul) return;
    setState(() => _mesgul = true);
    try {
      final j = await f();
      if (!mounted) return;
      if (j['etkinlik'] is Map) setState(() => _e = Etkinlik.json(j['etkinlik'] as Map));
      final m = '${j['mesaj'] ?? tamam ?? ''}';
      if (m.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    } catch (e) {
      Hata.goster(e);
    } finally {
      if (mounted) setState(() => _mesgul = false);
    }
  }

  Future<void> _fotoEkle(Etkinlik e) async {
    final kalan = 5 - e.fotolar.length;
    if (kalan <= 0) return;
    final xs = await ImagePicker().pickMultiImage(maxWidth: 2000, imageQuality: 88, limit: kalan > 1 ? kalan : null);
    if (xs.isEmpty) return;
    await _islem(() => EtkinlikApi.gonder('foto', {'id': '${e.id}'}, fotolar: xs.take(kalan).map((x) => x.path).toList()),
        tamam: 'Fotoğraflar eklendi.');
  }

  Future<void> _paylas(Etkinlik e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Fotoğrafları paylaş'),
        content: Text('${e.fotolar.length} fotoğraf etkinlik bilgisiyle birlikte KıyıdanPaylaş akışında ve @kiyidanav Instagram hesabında yayınlanacak. '
            'Paylaşımdan sonra fotoğraf eklenemez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Paylaş')),
        ],
      ),
    );
    if (ok == true) await _islem(() => EtkinlikApi.gonder('paylas', {'id': '${e.id}'}));
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    return Scaffold(
      appBar: AppBar(
        title: Text(e?.mera ?? 'Etkinlik'),
        actions: [
          if (e != null)
            IconButton(
              tooltip: 'Etkinliği paylaş',
              icon: const Icon(Icons.share_outlined),
              onPressed: () => Share.share(etkinlikPaylasimMetni(e), subject: 'KıyıdanAv etkinliği', sharePositionOrigin: Sharer.origin(context)),
            ),
          if (e != null && e.duzenleyebilir)
            IconButton(
              tooltip: 'Düzenle',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final y = await Navigator.of(context).push<Etkinlik>(MaterialPageRoute(builder: (_) => EtkinlikFormEkrani(eski: e)));
                if (y != null && mounted) setState(() => _e = y);
              },
            ),
          if (e != null && e.yonetici)
            IconButton(
              tooltip: 'Etkinliği sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                          title: const Text('Etkinlik silinsin mi?'),
                          content: const Text('Etkinlik listelerden kalkar. Bu işlem geri alınamaz.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sil')),
                          ],
                        ));
                if (ok == true) {
                  await _islem(() => EtkinlikApi.gonder('sil', {'id': '${e.id}'}));
                  if (mounted) Navigator.of(context).pop();
                }
              },
            ),
        ],
      ),
      body: e == null
          ? Center(child: _hata == null ? const CircularProgressIndicator(color: Tide.turuncu) : Text(_hata!))
          : RefreshIndicator(
              onRefresh: _yukle,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
                if (!e.aktif)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: const Color(0xFFEFECE2), borderRadius: BorderRadius.circular(10)),
                    child: const Text('Geçmiş etkinlik. Görüntülenebilir; yalnız yöneticiler düzenler.'),
                  ),
                Row(children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFFFFE3D3),
                    backgroundImage: e.sahipAvatar.isNotEmpty ? NetworkImage(e.sahipAvatar) : null,
                    child: e.sahipAvatar.isEmpty ? const Icon(Icons.person, color: Tide.turuncu) : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.sahipAd, style: const TextStyle(fontWeight: FontWeight.w800)),
                      const Text('Etkinliği açan', style: TextStyle(fontSize: 12.5, color: Color(0xFF77766A))),
                    ]),
                  ),
                  _KisiRozeti(e: e),
                ]),
                const SizedBox(height: 12),
                _Bilgi(ikon: Icons.place, baslik: 'Mera', deger: e.mera),
                _Bilgi(ikon: Icons.event, baslik: 'Gün ve saat', deger: '${e.tarihYazi} · ${e.saatYazi}'),
                _Bilgi(ikon: Icons.directions_car, baslik: 'Ulaşım', deger: e.ulasim),
                _Bilgi(ikon: Icons.phishing, baslik: 'Avlanma stili', deger: e.stil.join(', ')),
                _Bilgi(ikon: Icons.groups, baslik: 'Katılım', deger: '${e.gelen} geliyor · ${e.kontenjan} kişilik'),
                if (e.aciklama.isNotEmpty) _Bilgi(ikon: Icons.notes, baslik: 'Açıklama', deger: e.aciklama),
                if (e.lat != null && e.lon != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: OutlinedButton.icon(
                      onPressed: () => yolTarifiAc(context, e.lat!, e.lon!, e.mera),
                      icon: const Icon(Icons.directions),
                      label: const Text('Konuma git'),
                    ),
                  ),
                const SizedBox(height: 14),
                // Katılım
                if (e.aktif && !e.basladiVeBitti)
                  Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: e.cevabim == 'geliyorum' ? Tide.yosun : Tide.turuncu, minimumSize: const Size(0, 48)),
                        onPressed: _mesgul || (e.dolu && e.cevabim != 'geliyorum')
                            ? null
                            : () => _islem(() => EtkinlikApi.gonder('cevap', {'id': '${e.id}', 'cevap': 'geliyorum'}),
                                tamam: 'Katılımın etkinlik sahibine bildirildi.'),
                        icon: const Icon(Icons.check),
                        label: Text(e.cevabim == 'geliyorum' ? 'Geliyorum ✓' : (e.dolu ? 'Dolu' : 'Geliyorum'),
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                    if (!e.sahibim) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              backgroundColor: e.cevabim == 'gelmiyorum' ? const Color(0xFFFDE2DF) : null,
                              foregroundColor: Tide.mercan),
                          onPressed: _mesgul ? null : () => _islem(() => EtkinlikApi.gonder('cevap', {'id': '${e.id}', 'cevap': 'gelmiyorum'})),
                          icon: const Icon(Icons.close),
                          label: const Text('Gelmiyorum', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ]),
                if (e.grupVar && (e.rolum.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Tide.derin, minimumSize: const Size(0, 48)),
                      onPressed: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => EtkinlikGrupEkrani(id: e.id, baslik: e.mera))),
                      icon: const Icon(Icons.forum_outlined),
                      label: Text(e.grupKapali ? 'Etkinlik grubu (konuşma kapalı)' : 'Etkinlik grubu',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (e.aktif)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), foregroundColor: Tide.turuncu),
                      onPressed: () => Share.share(etkinlikPaylasimMetni(e), subject: 'KıyıdanAv etkinliği', sharePositionOrigin: Sharer.origin(context)),
                      icon: const Icon(Icons.share),
                      label: const Text('Etkinliği paylaş', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                const SizedBox(height: 18),
                Text('Katılanlar (${e.katilimcilar.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Tide.zeytinKoyu)),
                const SizedBox(height: 6),
                if (e.katilimcilar.isEmpty)
                  const Text('Henüz katılan yok.', style: TextStyle(color: Color(0xFF77766A)))
                else
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final k in e.katilimcilar) Chip(avatar: const Icon(Icons.person, size: 16), label: Text(k.ad)),
                  ]),
                // Fotoğraflar (etkinlik başladıktan sonra; en çok 5)
                const SizedBox(height: 18),
                Text('Etkinlik fotoğrafları (${e.fotolar.length}/5)',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: Tide.zeytinKoyu)),
                const SizedBox(height: 6),
                if (e.fotolar.isNotEmpty)
                  SizedBox(
                    height: 110,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: e.fotolar.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(e.fotolar[i].url, width: 110, height: 110, fit: BoxFit.cover),
                        ),
                        if ((e.sahibim && e.aktif && e.paylasim.isEmpty) || e.yonetici)
                          Positioned(
                            right: 2,
                            top: 2,
                            child: IconButton.filledTonal(
                              iconSize: 16,
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _islem(() => EtkinlikApi.gonder('foto_sil', {'id': '${e.id}', 'foto': '${e.fotolar[i].id}'})),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                      ]),
                    ),
                  ),
                if ((e.sahibim || e.yonetici) && e.paylasim.isEmpty) ...[
                  const SizedBox(height: 8),
                  if (!e.basladi)
                    const Text('Fotoğrafları etkinlik başladıktan sonra ekleyebilirsin.', style: TextStyle(color: Color(0xFF77766A)))
                  else
                    Row(children: [
                      if (e.fotolar.length < 5)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _mesgul ? null : () => _fotoEkle(e),
                            icon: const Icon(Icons.add_photo_alternate_outlined),
                            label: const Text('Fotoğraf ekle'),
                          ),
                        ),
                      if (e.fotolar.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
                            onPressed: _mesgul ? null : () => _paylas(e),
                            icon: const Icon(Icons.send),
                            label: const Text('Paylaş'),
                          ),
                        ),
                      ],
                    ]),
                ],
                if (e.paylasim == 'isleniyor')
                  const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('KıyıdanPaylaş\'ta yayınlandı; Instagram paylaşımı hazırlanıyor.', style: TextStyle(color: Tide.yosun))),
                if (e.paylasim == 'paylasildi')
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      const Expanded(child: Text('Fotoğraflar KıyıdanPaylaş ve Instagram\'da paylaşıldı.', style: TextStyle(color: Tide.yosun))),
                      if (e.igLink.isNotEmpty)
                        TextButton(
                            onPressed: () => launchUrl(Uri.parse(e.igLink), mode: LaunchMode.externalApplication),
                            child: const Text('Instagram')),
                    ]),
                  ),
              ]),
            ),
    );
  }
}

extension on Etkinlik {
  /// Bitiş saati geçtiyse katılım düğmeleri gizlenir
  bool get basladiVeBitti {
    final b = DateTime.tryParse('$gun $bit:00');
    final bas0 = baslangic;
    if (b == null || bas0 == null) return false;
    final bitis = b.isAfter(bas0) ? b : b.add(const Duration(days: 1));
    return bitis.isBefore(DateTime.now());
  }
}

class _Bilgi extends StatelessWidget {
  final IconData ikon;
  final String baslik, deger;
  const _Bilgi({required this.ikon, required this.baslik, required this.deger});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ikon, size: 20, color: Tide.turuncu),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(baslik, style: const TextStyle(fontSize: 12, color: Color(0xFF77766A))),
              Text(deger, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      );
}

// ============================================================ oluştur / düzenle
class EtkinlikFormEkrani extends StatefulWidget {
  final Etkinlik? eski;
  const EtkinlikFormEkrani({super.key, this.eski});
  @override
  State<EtkinlikFormEkrani> createState() => _EtkinlikFormEkraniState();
}

class _EtkinlikFormEkraniState extends State<EtkinlikFormEkrani> {
  final _mera = TextEditingController();
  final _aciklama = TextEditingController();
  double? _lat, _lon;
  String? _ulasim;
  final Set<String> _stil = {};
  DateTime? _gun;
  TimeOfDay? _bas, _bit;
  int _kisi = 6;
  List<String> _ulasimlar = const ['Özel araç', 'Toplu taşıma', 'Yürüyerek', 'Bisiklet / motosiklet', 'Tekne', 'Araç paylaşımı'];
  List<String> _stiller = const ['LRF', 'Spin', 'Shore jig', 'Surfcasting', 'Dip oltası', 'Şamandıra', 'Tekne', 'Tatlı su'];
  List<String>? _eksik;
  bool _gonderiliyor = false;

  @override
  void initState() {
    super.initState();
    final e = widget.eski;
    if (e != null) {
      _mera.text = e.mera;
      _aciklama.text = e.aciklama;
      _lat = e.lat;
      _lon = e.lon;
      _ulasim = e.ulasim;
      _stil.addAll(e.stil);
      _gun = DateTime.tryParse(e.gun);
      _bas = _saat(e.bas);
      _bit = _saat(e.bit);
      _kisi = e.kontenjan;
    }
    _durum();
  }

  TimeOfDay? _saat(String s) {
    final p = s.split(':');
    if (p.length < 2) return null;
    return TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p[1]) ?? 0);
  }

  Future<void> _durum() async {
    try {
      final j = await EtkinlikApi.al('durum');
      if (!mounted) return;
      setState(() {
        _eksik = widget.eski != null ? const [] : [for (final x in (j['eksik'] as List? ?? const [])) '$x'];
        _ulasimlar = [for (final x in (j['ulasim'] as List? ?? _ulasimlar)) '$x'];
        _stiller = [for (final x in (j['stil'] as List? ?? _stiller)) '$x'];
      });
    } catch (e) {
      if (mounted) setState(() => _eksik = const []);
      Hata.goster(e);
    }
  }

  Future<void> _haritadan() async {
    final s = await haritadanSec(context, baslik: 'Etkinlik merasını seç', kaydet: false);
    if (s == null || !mounted) return;
    setState(() {
      _lat = s.lat;
      _lon = s.lon;
      if (_mera.text.trim().isEmpty || _mera.text.endsWith(' yakını')) _mera.text = s.name;
    });
  }

  void _seciliMera() {
    final s = selectedSpot.value;
    setState(() {
      _lat = s.lat;
      _lon = s.lon;
      _mera.text = s.name;
    });
  }

  Future<void> _kaydet() async {
    String? h;
    if (_mera.text.trim().length < 2) h = 'Merayı yaz.';
    if (_lat == null) h ??= 'Konumu haritadan seç.';
    if (_ulasim == null) h ??= 'Ulaşım şeklini seç.';
    if (_stil.isEmpty) h ??= 'Avlanma stilini seç.';
    if (_gun == null || _bas == null || _bit == null) h ??= 'Günü ve saatleri seç.';
    if (h != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(h)));
      return;
    }
    setState(() => _gonderiliyor = true);
    try {
      final alan = {
        if (widget.eski != null) 'id': '${widget.eski!.id}',
        'mera': _mera.text.trim(),
        'lat': '$_lat',
        'lon': '$_lon',
        'ulasim': _ulasim!,
        'stil': _stil.join(','),
        'gun': _gunMetni(_gun!),
        'bas': _saatMetni(_bas!),
        'bit': _saatMetni(_bit!),
        'kontenjan': '$_kisi',
        'aciklama': _aciklama.text.trim(),
      };
      final j = await EtkinlikApi.gonder(widget.eski == null ? 'olustur' : 'duzenle', alan);
      if (!mounted) return;
      final e = Etkinlik.json(j['etkinlik'] as Map);
      if (widget.eski == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Etkinlik oluşturuldu; etkinlik grubu açıldı.')));
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => EtkinlikDetayEkrani(id: e.id)));
      } else {
        Navigator.of(context).pop(e);
      }
    } catch (e) {
      Hata.goster(e);
    } finally {
      if (mounted) setState(() => _gonderiliyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eksik = _eksik;
    return Scaffold(
      appBar: AppBar(title: Text(widget.eski == null ? 'Etkinlik oluştur' : 'Etkinliği düzenle')),
      body: eksik == null
          ? const Center(child: CircularProgressIndicator(color: Tide.turuncu))
          : eksik.isNotEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.badge_outlined, size: 48, color: Tide.turuncu),
                    const SizedBox(height: 12),
                    const Text('Etkinlik açmak için profilin tam olmalı',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text('Eksik: ${eksik.join(', ')}', textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    const Text('Ad ve soyad Hesabım › Hesap bilgilerim, profil fotoğrafı Hesabım › Profilim bölümünden eklenir.',
                        textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF77766A))),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: Tide.turuncu),
                      onPressed: () async {
                        await ProfilEkrani.ac(context);
                        if (mounted) {
                          setState(() => _eksik = null);
                          _durum();
                        }
                      },
                      icon: const Icon(Icons.person),
                      label: const Text('Profilimi tamamla'),
                    ),
                  ]),
                )
              : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
                  TextField(
                    controller: _mera,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Mera neresi?', hintText: 'ör. Sarayburnu, Kerpe sahili'),
                  ),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _haritadan,
                        icon: const Icon(Icons.map_outlined),
                        label: Text(_lat == null ? 'Haritadan konum seç' : 'Konum seçildi ✓'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _seciliMera,
                        icon: const Icon(Icons.place_outlined),
                        label: Text(selectedSpot.value.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ]),
                  if (_lat != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Konum: ${_lat!.toStringAsFixed(4)}, ${_lon!.toStringAsFixed(4)}',
                          style: const TextStyle(fontSize: 12.5, color: Color(0xFF77766A))),
                    ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _ulasim,
                    decoration: const InputDecoration(labelText: 'Ulaşım şekli'),
                    items: [for (final u in _ulasimlar) DropdownMenuItem(value: u, child: Text(u))],
                    onChanged: (v) => setState(() => _ulasim = v),
                  ),
                  const SizedBox(height: 14),
                  const Text('Avlanma stili', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final s in _stiller)
                      FilterChip(
                        label: Text(s),
                        selected: _stil.contains(s),
                        selectedColor: const Color(0xFFFFE3D3),
                        onSelected: (v) => setState(() => v ? _stil.add(s) : _stil.remove(s)),
                      ),
                  ]),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final n = DateTime.now();
                      final d = await showDatePicker(
                          context: context, initialDate: _gun ?? n, firstDate: DateTime(n.year, n.month, n.day), lastDate: n.add(const Duration(days: 120)));
                      if (d != null) setState(() => _gun = d);
                    },
                    icon: const Icon(Icons.calendar_month),
                    label: Text(_gun == null ? 'Etkinliğin günü' : etkinlikTarih(_gunMetni(_gun!))),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _bas ?? const TimeOfDay(hour: 6, minute: 0));
                          if (t != null) setState(() => _bas = t);
                        },
                        icon: const Icon(Icons.schedule),
                        label: Text(_bas == null ? 'Başlangıç' : 'Başlangıç ${_saatMetni(_bas!)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final t = await showTimePicker(context: context, initialTime: _bit ?? const TimeOfDay(hour: 10, minute: 0));
                          if (t != null) setState(() => _bit = t);
                        },
                        icon: const Icon(Icons.schedule_outlined),
                        label: Text(_bit == null ? 'Bitiş' : 'Bitiş ${_saatMetni(_bit!)}'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Row(children: [
                    const Expanded(child: Text('Katılacak kişi sayısı', style: TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(onPressed: _kisi > 2 ? () => setState(() => _kisi--) : null, icon: const Icon(Icons.remove_circle_outline)),
                    Text('$_kisi', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    IconButton(onPressed: _kisi < 200 ? () => setState(() => _kisi++) : null, icon: const Icon(Icons.add_circle_outline)),
                  ]),
                  TextField(
                    controller: _aciklama,
                    maxLength: 600,
                    maxLines: 4,
                    decoration: const InputDecoration(
                        labelText: 'Açıklama (isteğe bağlı)', hintText: 'Buluşma noktası, getirilecek takım, yem… Telefon numarası yazma.'),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                      'Etkinlik açılınca bir etkinlik grubu kurulur; "Geliyorum" diyenler gruba eklenir. Etkinlikten sonra en fazla 5 fotoğraf ekleyip '
                      'KıyıdanPaylaş ve Instagram\'da paylaşabilirsin. Bitişten 24 saat sonra etkinlik geçmiş etkinliklere taşınır.',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFF77766A))),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Tide.turuncu, minimumSize: const Size(0, 50)),
                    onPressed: _gonderiliyor ? null : _kaydet,
                    child: Text(widget.eski == null ? 'Etkinliği oluştur' : 'Değişiklikleri kaydet',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                ]),
    );
  }
}

// ============================================================ grup sohbeti
class EtkinlikGrupEkrani extends StatefulWidget {
  final int id;
  final String baslik;
  const EtkinlikGrupEkrani({super.key, required this.id, required this.baslik});
  @override
  State<EtkinlikGrupEkrani> createState() => _EtkinlikGrupEkraniState();
}

class _EtkinlikGrupEkraniState extends State<EtkinlikGrupEkrani> {
  final _m = <Map<String, dynamic>>[];
  final _yaz = TextEditingController();
  final _kay = ScrollController();
  List<Map<String, dynamic>> _uyeler = const [];
  String _rol = '';
  bool _kapali = false;
  String? _hata;
  Timer? _t;
  int _son = 0;

  bool get _admin => _rol == 'admin';

  @override
  void initState() {
    super.initState();
    _cek();
    _t = Timer.periodic(const Duration(seconds: 6), (_) => _cek());
  }

  @override
  void dispose() {
    _t?.cancel();
    _yaz.dispose();
    _kay.dispose();
    super.dispose();
  }

  Future<void> _cek({bool bastan = false}) async {
    try {
      if (bastan) {
        _son = 0;
        _m.clear();
      }
      final j = await EtkinlikApi.al('grup', {'id': '${widget.id}', 'son': '$_son'});
      if (!mounted) return;
      final yeni = [for (final x in (j['mesajlar'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      setState(() {
        _rol = '${j['rol'] ?? ''}';
        _kapali = j['kapali'] == true;
        _uyeler = [for (final x in (j['uyeler'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
        _m.addAll(yeni);
        if (yeni.isNotEmpty) _son = tInt(yeni.last['id']);
        _hata = null;
      });
      if (yeni.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_kay.hasClients) _kay.jumpTo(_kay.position.maxScrollExtent);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _hata = '$e');
    }
  }

  Future<void> _gonder() async {
    final t = _yaz.text.trim();
    if (t.isEmpty) return;
    try {
      await EtkinlikApi.gonder('grup_gonder', {'id': '${widget.id}', 'metin': t});
      _yaz.clear();
      _cek();
    } catch (e) {
      Hata.goster(e);
    }
  }

  Future<void> _yonet(String islem, [Map<String, String> ek = const {}]) async {
    try {
      await EtkinlikApi.gonder('grup_yonet', {'id': '${widget.id}', 'islem': islem, ...ek});
      if (islem == 'sil') {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      _cek(bastan: true);
    } catch (e) {
      Hata.goster(e);
    }
  }

  Future<bool> _onay(String baslik, String metin) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(title: Text(baslik), content: Text(metin), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Evet')),
        ]),
      ) ==
      true;

  void _uyeListesi() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Grup üyeleri (${_uyeler.length})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          for (final u in _uyeler)
            ListTile(
              leading: Icon(u['rol'] == 'admin' ? Icons.shield_outlined : (u['rol'] == 'sahip' ? Icons.star_outline : Icons.person_outline)),
              title: Text('${u['ad']}'),
              subtitle: Text(u['rol'] == 'admin' ? 'Yönetici' : (u['rol'] == 'sahip' ? 'Etkinliği açan' : 'Katılımcı')),
              trailing: _admin && u['rol'] == 'uye'
                  ? TextButton(
                      onPressed: () async {
                        Navigator.pop(c);
                        if (await _onay('Gruptan çıkarılsın mı?', '${u['ad']} gruptan atılacak.')) _yonet('at', {'kim': '${u['id']}'});
                      },
                      child: const Text('Gruptan at'))
                  : null,
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.baslik, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Üyeler', icon: const Icon(Icons.group_outlined), onPressed: _uyeListesi),
          if (_admin)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'kapat') _yonet(_kapali ? 'ac' : 'kapat');
                if (v == 'sil' && await _onay('Grup silinsin mi?', 'Tüm mesajlar silinir ve grup kapanır. Geri alınamaz.')) _yonet('sil');
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'kapat', child: Text(_kapali ? 'Konuşmaya aç' : 'Konuşmayı geçici kapat')),
                const PopupMenuItem(value: 'sil', child: Text('Grubu sil')),
              ],
            ),
        ],
      ),
      body: Column(children: [
        if (_kapali)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF3C4),
            padding: const EdgeInsets.all(8),
            child: const Text('Grup konuşmaya geçici olarak kapatıldı.', textAlign: TextAlign.center),
          ),
        Expanded(
          child: _hata != null && _m.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_hata!, textAlign: TextAlign.center)))
              : ListView.builder(
                  controller: _kay,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: _m.length,
                  itemBuilder: (_, i) {
                    final m = _m[i];
                    final benim = m['benim'] == true;
                    final sistem = tInt(m['kim']) == 0;
                    final silindi = m['silindi'] == true;
                    if (sistem) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text('${m['metin']}',
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Color(0xFF77766A))),
                      );
                    }
                    return Align(
                      alignment: benim ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: _admin && !silindi
                            ? () async {
                                if (await _onay('Mesaj silinsin mi?', '"${m['metin']}"')) _yonet('mesaj_sil', {'mesaj': '${m['id']}'});
                              }
                            : null,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
                          decoration: BoxDecoration(
                            color: benim ? const Color(0xFFFFE3D3) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE6E2D6)),
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (!benim)
                              Text('${m['ad']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Tide.derin)),
                            Text(silindi ? 'Bu mesaj yönetici tarafından silindi.' : '${m['metin']}',
                                style: TextStyle(fontStyle: silindi ? FontStyle.italic : null, color: silindi ? const Color(0xFF8A887B) : null)),
                            Text('${m['tarih']}'.length >= 16 ? '${m['tarih']}'.substring(11, 16) : '',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF8A887B))),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _yaz,
                  enabled: !_kapali || _admin,
                  maxLength: 600,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _gonder(),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: _kapali && !_admin ? 'Konuşma kapalı' : 'Mesaj yaz (telefon numarası paylaşma)',
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Tide.turuncu),
                onPressed: _kapali && !_admin ? null : _gonder,
                icon: const Icon(Icons.send, color: Colors.white),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Bildirimden açılış: etkinlik ya da grup
void etkinlikBildirimiAc(NavigatorState? nav, String tip, String hedef) {
  final id = int.tryParse(hedef);
  if (nav == null || id == null || id <= 0) return;
  if (tip == 'etkinlik_grup') {
    nav.push(MaterialPageRoute(builder: (_) => EtkinlikGrupEkrani(id: id, baslik: 'Etkinlik grubu')));
  } else {
    nav.push(MaterialPageRoute(builder: (_) => EtkinlikDetayEkrani(id: id)));
  }
}
