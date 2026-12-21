import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'etkinlik.dart';
import 'share.dart';
import 'theme.dart';
import 'topluluk_api.dart';

/// 1.22.1: "Etkinliği paylaş" artık uygulama indirme sayfasına değil, doğrudan etkinliğe gider.
/// Paylaşılan metin etkinliğin kısa özetidir; katılım linki kiyidanav.com/etkinlik/?e=ID açılış sayfasıdır.
/// O sayfa uygulama yüklüyse kiyidanav://etkinlik/ID ile uygulamayı açar (main.dart dinler), değilse
/// indirme + üye girişi yolunu gösterir. Etkinliğin ayrıntısı ve katılım yine yalnız üyelere açıktır.
String etkinlikLinki(int id) => 'https://kiyidanav.com/etkinlik/?e=$id';
String etkinlikKisaAdres(int id) => 'kiyidanav.com/etkinlik/?e=$id';

/// Katılım linkinden etkinlik numarası: kiyidanav://etkinlik/12, kiyidanav://etkinlik?e=12,
/// https://kiyidanav.com/etkinlik/?e=12 (başka bağlantılar, ör. ana ekran kartı kiyidanav://mera → null)
int? etkinlikLinkId(Uri? u) {
  if (u == null) return null;
  String? ham;
  if (u.scheme == 'kiyidanav' && u.host == 'etkinlik') {
    ham = u.queryParameters['e'] ?? (u.pathSegments.isNotEmpty ? u.pathSegments.first : null);
  } else if (u.scheme == 'https' && (u.host == 'kiyidanav.com' || u.host == 'www.kiyidanav.com') &&
      u.pathSegments.isNotEmpty && u.pathSegments.first == 'etkinlik') {
    ham = u.queryParameters['e'];
  }
  final id = int.tryParse(ham ?? '');
  return id != null && id > 0 ? id : null;
}

/// Linkle gelen etkinliği açar. Kural korunur: üye değilse üyelik/giriş istenir, etkinlik açılmaz
/// (sunucu da üye olmayana etkinlik vermez). Profil eksikse detay ekranı zaten eksikleri gösterir.
Future<void> etkinlikLinkiAc(GlobalKey<NavigatorState> navKey, int id) async {
  for (var i = 0; i < 20 && navKey.currentContext == null; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  final ctx = navKey.currentContext;
  if (ctx == null || !ctx.mounted) return;
  if (!await Topluluk.uyeHazir(ctx, 'Etkinliğe katılmak') || !ctx.mounted) return;
  etkinlikBildirimiAc(navKey.currentState, 'etkinlik', '$id');
}

/// Açıklamayı tek satıra indirip [max] karakterde keser
String etkinlikKisaAciklama(String s, {int max = 140}) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length <= max) return t;
  final k = t.substring(0, max);
  final b = k.lastIndexOf(' ');
  return '${(b > max * .6 ? k.substring(0, b) : k).trimRight()}…';
}

/// Paylaşım metni: özet + katılım linki. Katılımcı adları, koordinat ve grup bilgisi girmez.
String etkinlikPaylasimMetni(Etkinlik e) {
  final aciklama = etkinlikKisaAciklama(e.aciklama);
  final kalan = math.max(0, e.kontenjan - e.gelen);
  return [
    '🎣 Balıkçı buluşması: ${e.mera}',
    '📅 ${e.tarihYazi} · ${e.saatYazi}',
    if (e.stil.isNotEmpty || e.ulasim.isNotEmpty) '🎯 ${[if (e.stil.isNotEmpty) e.stil.join(', '), if (e.ulasim.isNotEmpty) e.ulasim].join(' · ')}',
    '👥 ${e.gelen}/${e.kontenjan} kişi${e.dolu ? ' (dolu)' : ' · $kalan yer kaldı'}',
    if (aciklama.isNotEmpty) ...['', aciklama],
    '',
    'Katılmak için 👇 (KıyıdanAv üyelerine açık)',
    etkinlikLinki(e.id),
  ].join('\n');
}

/// Paylaş menüsü: mesajla, Instagram hikâye, Instagram gönderi, linki kopyala
Future<void> etkinlikPaylasMenusu(BuildContext context, Etkinlik e) async {
  final secim = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Etkinliği paylaş', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Tide.zeytinKoyu)),
        ),
        ListTile(
          leading: const Icon(Icons.chat_outlined, color: Tide.yosun),
          title: const Text('Mesajla paylaş'),
          subtitle: const Text('WhatsApp, Telegram, SMS… özet + katılım linki'),
          onTap: () => Navigator.pop(c, 'metin'),
        ),
        ListTile(
          leading: const _IgSimge(),
          title: const Text('Instagram Hikâye'),
          subtitle: const Text('1080×1920 görsel · link panoya kopyalanır'),
          onTap: () => Navigator.pop(c, 'hikaye'),
        ),
        ListTile(
          leading: const _IgSimge(),
          title: const Text('Instagram Gönderi'),
          subtitle: const Text('1080×1350 görsel · açıklama panoya kopyalanır'),
          onTap: () => Navigator.pop(c, 'gonderi'),
        ),
        ListTile(
          leading: const Icon(Icons.link, color: Tide.derinAcik),
          title: const Text('Katılım linkini kopyala'),
          onTap: () => Navigator.pop(c, 'link'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (secim == null || !context.mounted) return;
  final mesaj = ScaffoldMessenger.of(context);
  switch (secim) {
    case 'metin':
      Sharer.textOnly(etkinlikPaylasimMetni(e), context: context);
    case 'link':
      await Clipboard.setData(ClipboardData(text: etkinlikLinki(e.id)));
      mesaj.showSnackBar(const SnackBar(content: Text('Katılım linki kopyalandı.')));
    case 'hikaye':
    case 'gonderi':
      final hikaye = secim == 'hikaye';
      final origin = Sharer.origin(context);
      if (hikaye && !await _hikayeRehberi(context)) return;
      if (!context.mounted) return;
      mesaj.showSnackBar(const SnackBar(content: Text('Görsel hazırlanıyor…'), duration: Duration(seconds: 2)));
      try {
        final png = await EtkinlikGorseli.ciz(e, hikaye: hikaye);
        // Instagram görselin yanındaki metni almaz: özet + link panoya kopyalanır
        await Clipboard.setData(ClipboardData(text: hikaye ? etkinlikLinki(e.id) : etkinlikPaylasimMetni(e)));
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/kiyidanav-etkinlik-${e.id}-${hikaye ? 'hikaye' : 'gonderi'}.png');
        await f.writeAsBytes(png, flush: true);
        mesaj.hideCurrentSnackBar();
        mesaj.showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(hikaye
              ? 'Link panoya kopyalandı. Instagram › Hikâye › çıkartma › BAĞLANTI › yapıştır; kesikli yere koy.'
              : 'Açıklama ve link panoya kopyalandı. Instagram\'ı seç › Gönderi; açıklamaya yapıştır.'),
        ));
        unawaited(Share.shareXFiles([XFile(f.path, mimeType: 'image/png')], sharePositionOrigin: origin)
            .then((_) {}, onError: (_) {}));
      } catch (err) {
        mesaj.hideCurrentSnackBar();
        mesaj.showSnackBar(const SnackBar(content: Text('Görsel hazırlanamadı. Mesajla paylaşmayı dene.')));
      }
  }
}

/// Instagram'da görseldeki yazı tıklanmaz; tıklanabilir link için Bağlantı çıkartması adımları.
/// Instagram uygulamalara hikâyeye link ekleme izni vermediği için bu adım kullanıcıdadır.
Future<bool> _hikayeRehberi(BuildContext context) async {
  Widget adim(String no, String metin) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 12, backgroundColor: Tide.yosun, child: Text(no, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800))),
          const SizedBox(width: 10),
          Expanded(child: Text(metin, style: const TextStyle(height: 1.3))),
        ]),
      );
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Link tıklanabilsin'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Instagram hikâyede görseldeki yazıya dokunulamaz. Linkin çalışması için Instagram\'ın "Bağlantı" çıkartmasını eklemelisin:',
              style: TextStyle(color: Tide.zeytinKoyu)),
          const SizedBox(height: 14),
          adim('1', 'Katılım linki panoya kopyalanacak.'),
          adim('2', 'Açılan menüden Instagram › Hikâye\'yi seç.'),
          adim('3', 'Üstteki çıkartma simgesine dokun › BAĞLANTI › linki yapıştır › Bitti.'),
          adim('4', 'Çıkartmayı görseldeki kesikli çerçevenin içine yerleştir ve paylaş.'),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Devam')),
      ],
    ),
  );
  return r == true;
}

class _IgSimge extends StatelessWidget {
  const _IgSimge();
  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          gradient: const LinearGradient(
              colors: [Color(0xFFFEDA75), Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF), Color(0xFF4F5BD5)],
              begin: Alignment.bottomLeft,
              end: Alignment.topRight),
        ),
        child: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 17),
      );
}

/// Etkinlik özetinden Instagram görseli (hikâye 1080×1920, gönderi 1080×1350). Canlı, parlak palet.
class EtkinlikGorseli {
  static const genislik = 1080;
  static ui.Image? _logo;

  static Future<ui.Image?> _logoYukle() async {
    if (_logo != null) return _logo;
    try {
      final data = await rootBundle.load('assets/brand/logo.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: 220);
      return _logo = (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> ciz(Etkinlik e, {bool hikaye = true, bool logo = true}) async {
    final h = hikaye ? 1920 : 1350;
    final lg = logo ? await _logoYukle() : null;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec, Rect.fromLTWH(0, 0, genislik.toDouble(), h.toDouble()));
    boya(c, e, h.toDouble(), logo: lg);
    final pic = rec.endRecording();
    final img = await pic.toImage(genislik, h);
    pic.dispose();
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (b == null) throw StateError('png');
    return b.buffer.asUint8List();
  }

  static const _turuncu = Color(0xFFFF7A1A), _sari = Color(0xFFFFD23F), _koyu = Color(0xFF0B3C5D);

  static void boya(Canvas c, Etkinlik e, double h, {ui.Image? logo}) {
    const w = 1080.0;
    final hikaye = h > 1500;
    final k = hikaye ? 1.0 : .82; // gönderide her şey biraz küçük
    final tam = Rect.fromLTWH(0, 0, w, h);

    // Zemin: parlak gökyüzü → turkuaz deniz
    c.drawRect(
        tam,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1E88E5), Color(0xFF00B4D8), Color(0xFF00C2A8)],
            stops: [0, .55, 1],
          ).createShader(tam));
    // Güneş + ışın huzmeleri
    final gunes = Offset(w * .82, h * .12);
    for (var i = 0; i < 9; i++) {
      final a = -math.pi / 2 + (i - 4) * .32;
      final p = Path()
        ..moveTo(gunes.dx, gunes.dy)
        ..lineTo(gunes.dx + math.cos(a - .07) * h * 1.3, gunes.dy + math.sin(a - .07) * h * 1.3 + h)
        ..lineTo(gunes.dx + math.cos(a + .07) * h * 1.3, gunes.dy + math.sin(a + .07) * h * 1.3 + h)
        ..close();
      c.drawPath(p, Paint()..color = Colors.white.withValues(alpha: .05));
    }
    c.drawCircle(gunes, 260, Paint()..shader = RadialGradient(colors: [_sari.withValues(alpha: .75), _sari.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: gunes, radius: 260)));
    c.drawCircle(gunes, 92, Paint()..color = const Color(0xFFFFF3B0));
    // Dalga şeritleri (alt)
    for (var j = 0; j < 3; j++) {
      final y0 = h * (.80 + j * .065);
      final p = Path()..moveTo(0, y0);
      for (double x = 0; x <= w; x += 20) {
        p.lineTo(x, y0 + math.sin(x / 90 + j) * 14);
      }
      p
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      c.drawPath(p, Paint()..color = Colors.white.withValues(alpha: .10 + j * .04));
    }

    const pad = 70.0;
    var y = hikaye ? 120.0 : 60.0;

    // Üst: logo + KıyıdanAv
    var x = pad;
    if (logo != null) {
      final r = Rect.fromLTWH(pad, y, 96 * k, 96 * k);
      c.drawCircle(r.center, r.width / 2 + 5, Paint()..color = Colors.white);
      c.save();
      c.clipPath(Path()..addOval(r));
      c.drawImageRect(logo, Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()), r, Paint()..filterQuality = FilterQuality.high);
      c.restore();
      x = pad + 96 * k + 24;
    }
    _yaz(c, 'KıyıdanAv', Offset(x, y + 6 * k), boy: 54 * k, aile: 'Lobster', golge: true);
    _yaz(c, 'Balıkçı buluşması', Offset(x + 4, y + 66 * k), boy: 28 * k, renk: const Color(0xFFE8FBFF));
    y += 150 * k;

    // Etiket (eğik parlak)
    c.save();
    c.translate(pad + 10, y + 30 * k);
    c.rotate(-.05);
    final et = _tp('BİRLİKTE AVLANALIM', boy: 30 * k, renk: _koyu, kalin: true, harf: 2);
    final etR = RRect.fromRectAndRadius(Rect.fromLTWH(-6, -et.height / 2 - 16, et.width + 52, et.height + 32), const Radius.circular(40));
    c.drawRRect(etR.shift(const Offset(0, 6)), Paint()..color = Colors.black.withValues(alpha: .18));
    c.drawRRect(etR, Paint()..shader = const LinearGradient(colors: [_sari, Color(0xFFFFB703)]).createShader(etR.outerRect));
    et.paint(c, Offset(20, -et.height / 2));
    c.restore();
    y += 90 * k;

    // Mera adı (büyük, gölgeli)
    final ad = _tp(e.mera, boy: (e.mera.length > 22 ? 70 : 86) * k, kalin: true, genis: w - pad * 2, satir: 2, golge: true);
    ad.paint(c, Offset(pad, y));
    y += ad.height + 34 * k;

    // Beyaz cam panel: tarih, saat, stil, kişi, açıklama
    final aciklama = etkinlikKisaAciklama(e.aciklama, max: hikaye ? 150 : 110);
    final satirlar = <(String, String)>[
      ('TARİH', e.tarihYazi),
      ('SAAT', e.saatYazi),
      if (e.stil.isNotEmpty || e.ulasim.isNotEmpty) ('AV', [if (e.stil.isNotEmpty) e.stil.join(', '), if (e.ulasim.isNotEmpty) e.ulasim].join(' · ')),
      ('KATILIM', '${e.gelen} / ${e.kontenjan} kişi${e.dolu ? ' · dolu' : ''}'),
    ];
    final ic = w - pad * 2 - 80;
    final satirH = 96.0 * k;
    final acTp = aciklama.isEmpty ? null : _tp(aciklama, boy: 31 * k, renk: const Color(0xFF34505E), genis: ic, satir: 3);
    final panelH = 44 * k + satirlar.length * satirH + (acTp == null ? 0 : acTp.height + 40 * k) + 20 * k;
    final panel = RRect.fromRectAndRadius(Rect.fromLTWH(pad, y, w - pad * 2, panelH), Radius.circular(42 * k));
    c.drawRRect(panel.shift(const Offset(0, 14)), Paint()..color = const Color(0xFF003049).withValues(alpha: .22)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    c.drawRRect(panel, Paint()..color = Colors.white.withValues(alpha: .94));
    var py = y + 40 * k;
    for (var i = 0; i < satirlar.length; i++) {
      final (etiket, deger) = satirlar[i];
      final renk = [_turuncu, const Color(0xFF00A6D6), const Color(0xFF2BB673), const Color(0xFFE5386D)][i % 4];
      c.drawCircle(Offset(pad + 58, py + 34 * k), 15 * k, Paint()..color = renk);
      _yaz(c, etiket, Offset(pad + 96, py), boy: 22 * k, renk: renk, kalin: true, harf: 2);
      _yaz(c, deger, Offset(pad + 96, py + 28 * k), boy: 38 * k, renk: _koyu, kalin: true, genis: ic - 30);
      py += satirH;
    }
    if (acTp != null) {
      c.drawLine(Offset(pad + 40, py + 4), Offset(w - pad - 40, py + 4), Paint()..color = const Color(0xFFDCEBF0)..strokeWidth = 2);
      acTp.paint(c, Offset(pad + 40, py + 22 * k));
    }
    y += panelH + (hikaye ? 70 : 34) * k;

    // Parlak buton. Instagram'da görseldeki yazıya dokunulamaz; tıklanabilir link yalnız "Bağlantı"
    // çıkartmasıyla olur. Hikâyede butonun altında çıkartma için kesikli bir yer bırakılır.
    final btnH = 118.0 * k;
    final btn = RRect.fromRectAndRadius(Rect.fromLTWH(pad, y, w - pad * 2, btnH), Radius.circular(btnH / 2));
    c.drawRRect(btn.shift(const Offset(0, 10)), Paint()..color = const Color(0xFFB23A00).withValues(alpha: .35));
    c.drawRRect(btn, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFA24C), _turuncu, Color(0xFFF2541B)]).createShader(btn.outerRect));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(pad + 30, y + 10, w - pad * 2 - 60, btnH * .38), Radius.circular(btnH)), Paint()..color = Colors.white.withValues(alpha: .22));
    final bt = _tp(hikaye ? 'KATILMAK İÇİN ALTTAKİ LİNKE DOKUN' : 'KATILIM LİNKİ AÇIKLAMADA', boy: (hikaye ? 36 : 40) * k, kalin: true, harf: 1, golge: true);
    bt.paint(c, Offset((w - bt.width) / 2, y + (btnH - bt.height) / 2));
    y += btnH + 26 * k;
    if (hikaye) {
      // Aşağı ok + Bağlantı çıkartmasının konacağı kesikli yer
      final ok = Path()
        ..moveTo(w / 2 - 30, y)
        ..lineTo(w / 2 + 30, y)
        ..lineTo(w / 2, y + 34)
        ..close();
      c.drawPath(ok, Paint()..color = Colors.white);
      y += 50;
      final yer = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, y + 66), width: 620, height: 132), const Radius.circular(36));
      c.drawRRect(yer, Paint()..color = Colors.white.withValues(alpha: .16));
      final kesik = Paint()
        ..color = Colors.white.withValues(alpha: .85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      for (final m in (Path()..addRRect(yer)).computeMetrics()) {
        for (double d = 0; d < m.length; d += 34) {
          c.drawPath(m.extractPath(d, math.min(d + 20, m.length)), kesik);
        }
      }
      y += 132 + 30;
    }
    final adres = _tp(etkinlikKisaAdres(e.id), boy: 40 * k, kalin: true, golge: true);
    adres.paint(c, Offset((w - adres.width) / 2, y));
    y += adres.height + 10;
    final not = _tp('Uygulamada üye girişi yap, "Geliyorum" de.', boy: 28 * k, renk: const Color(0xFFEFFFFF));
    not.paint(c, Offset((w - not.width) / 2, y));
  }

  static TextPainter _tp(String s,
      {double boy = 30,
      Color renk = Colors.white,
      bool kalin = false,
      double genis = 940,
      int satir = 1,
      double harf = 0,
      String aile = Tide.font,
      bool golge = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontFamily: aile,
          fontSize: boy,
          color: renk,
          fontWeight: kalin ? FontWeight.w800 : FontWeight.w400,
          letterSpacing: harf,
          height: 1.18,
          shadows: golge ? const [Shadow(color: Color(0x66003049), offset: Offset(0, 4), blurRadius: 10)] : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: satir,
      ellipsis: '…',
    )..layout(maxWidth: genis);
    return tp;
  }

  static void _yaz(Canvas c, String s, Offset o,
          {double boy = 30,
          Color renk = Colors.white,
          bool kalin = false,
          double genis = 900,
          double harf = 0,
          String aile = Tide.font,
          bool golge = false}) =>
      _tp(s, boy: boy, renk: renk, kalin: kalin, genis: genis, harf: harf, aile: aile, golge: golge).paint(c, o);
}
