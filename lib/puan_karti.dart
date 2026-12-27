import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'puan_iste.dart';
import 'theme.dart';
import 'updates.dart';

/// 1.24.0: Mera raporunun ve Kıyıdabiri sohbetinin altında, mağazanın yorum sayfasını açan kart.
/// Düğmeye basılınca ya da kapatılınca bir daha çıkmaz. Herkese aynı metin gösterilir, karşılığında ödül verilmez.
class PuanKarti extends StatefulWidget {
  const PuanKarti({super.key, this.magazayiAc = AppUpdate.degerlendir, this.kenar = 16});

  final Future<void> Function() magazayiAc;

  /// Sağ-sol boşluk
  final double kenar;

  /// Bir yerde kapatılınca diğer ekrandaki kart da hemen kaybolur
  static final kapandi = ValueNotifier<bool>(false);

  static const gizliKey = 'puan_karti_gizli';

  @override
  State<PuanKarti> createState() => _PuanKartiState();
}

class _PuanKartiState extends State<PuanKarti> {
  bool _goster = false;

  @override
  void initState() {
    super.initState();
    PuanKarti.kapandi.addListener(_kapandi);
    _oku();
  }

  @override
  void dispose() {
    PuanKarti.kapandi.removeListener(_kapandi);
    super.dispose();
  }

  void _kapandi() {
    if (mounted) setState(() {});
  }

  Future<void> _oku() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (mounted && p.getBool(PuanKarti.gizliKey) != true) setState(() => _goster = true);
    } catch (_) {}
  }

  Future<void> _gizle() async {
    PuanKarti.kapandi.value = true;
    try {
      await (await SharedPreferences.getInstance()).setBool(PuanKarti.gizliKey, true);
    } catch (_) {}
  }

  Future<void> _ac() async {
    final m = ScaffoldMessenger.maybeOf(context);
    try {
      await widget.magazayiAc();
    } catch (_) {
      m?.showSnackBar(const SnackBar(content: Text('Mağaza açılamadı. Biraz sonra yeniden dene.')));
      return; // kart kalsın
    }
    await PuanIste.magazayaGidildi(); // aynı kişiye hemen ardından pencere de açılmasın
    await _gizle();
  }

  @override
  Widget build(BuildContext context) {
    if (!_goster || PuanKarti.kapandi.value) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.fromLTRB(widget.kenar, 14, widget.kenar, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF1E8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Tide.somon),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.star_rounded, color: Color(0xFFF4A522), size: 28),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('KıyıdanAv\'ı değerlendir',
                  style: TextStyle(color: Tide.kaya, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'Kapat',
              onPressed: _gizle,
              icon: const Icon(Icons.close, size: 20, color: Tide.zeytinKoyu),
            ),
          ]),
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: Text('Puanın ve yorumun diğer balıkçıların uygulamayı bulmasına yardım eder.',
                style: TextStyle(color: Tide.zeytinKoyu, fontSize: 14, height: 1.35)),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Tide.turuncu, minimumSize: const Size.fromHeight(46)),
              onPressed: _ac,
              icon: const Icon(Icons.rate_review_outlined),
              label: const Text('Puan ver ve yorum yaz'),
            ),
          ),
        ]),
      ),
    );
  }
}
