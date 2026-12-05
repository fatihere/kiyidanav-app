import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// 1.21: kategori başlıklarındaki ışık geçişi için TEK ortak saat.
/// Menü hızını etkilememesi için:
/// - tüm başlıklar aynı saati paylaşır (başlık başına zamanlayıcı yok),
/// - ışık 4 sn'de bir 1,2 sn geçer; arada hiç kare istenmez,
/// - yalnız [etkin] doğruyken çalışır (Keşfet sekmesi açık, ekranda başlık var),
/// - çizim RepaintBoundary içinde, yalnız başlık şeridini yeniler.
class ParlamaSaati {
  ParlamaSaati._();
  static final deger = ValueNotifier<double>(-1); // -1: ışık yok
  static int _abone = 0;
  static Ticker? _ticker;
  static Timer? _timer;
  static bool Function() etkin = () => true;

  static const _gecis = Duration(milliseconds: 1200);
  static const _aralik = Duration(seconds: 4);

  static void abone() {
    _abone++;
    _timer ??= Timer.periodic(_aralik, (_) => _baslat());
  }

  static void ayril() {
    _abone = (_abone - 1).clamp(0, 1 << 30);
    if (_abone == 0) {
      _timer?.cancel();
      _timer = null;
      _ticker?.dispose();
      _ticker = null;
      deger.value = -1;
    }
  }

  static void _baslat() {
    if (_abone == 0 || !etkin()) return;
    if (SchedulerBinding.instance.lifecycleState != AppLifecycleState.resumed &&
        SchedulerBinding.instance.lifecycleState != null) {
      return;
    }
    _ticker ??= Ticker((e) {
      final t = e.inMicroseconds / _gecis.inMicroseconds;
      if (t >= 1) {
        _ticker?.stop();
        deger.value = -1;
      } else {
        deger.value = t;
      }
    });
    if (!_ticker!.isActive) _ticker!.start();
  }
}

/// Renkli başlık şeridinin üzerinden geçen ışık
class Parilti extends StatefulWidget {
  final Widget child;
  const Parilti({super.key, required this.child});

  @override
  State<Parilti> createState() => _PariltiState();
}

class _PariltiState extends State<Parilti> {
  bool _abone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final kapali = MediaQuery.of(context).disableAnimations;
    if (!kapali && !_abone) {
      ParlamaSaati.abone();
      _abone = true;
    } else if (kapali && _abone) {
      ParlamaSaati.ayril();
      _abone = false;
    }
  }

  @override
  void dispose() {
    if (_abone) ParlamaSaati.ayril();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_abone) return widget.child;
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(child: CustomPaint(painter: _IsikBoyasi(ParlamaSaati.deger))),
        ),
      ),
    ]);
  }
}

class _IsikBoyasi extends CustomPainter {
  final ValueNotifier<double> t;
  _IsikBoyasi(this.t) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v < 0) return;
    final w = size.width * 0.35;
    final x = -w + (size.width + 2 * w) * Curves.easeInOut.transform(v);
    final r = Rect.fromLTWH(x - w / 2, 0, w, size.height);
    canvas.drawRect(
      r,
      Paint()
        ..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)])
            .createShader(r),
    );
  }

  @override
  bool shouldRepaint(_IsikBoyasi old) => old.t != t;
}
