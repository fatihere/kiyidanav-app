import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// 1.20.1: mesajdaki bağlantılar (https://…, www.…, kiyidanav.com/…) tıklanabilir; telefonun tarayıcısında açılır.
class LinkliMetin extends StatefulWidget {
  final String metin;
  final TextStyle? stil;
  final Color? linkRengi;
  const LinkliMetin(this.metin, {super.key, this.stil, this.linkRengi});

  /// Metni düz ve bağlantı parçalarına böler (test için açık)
  static List<(String, Uri?)> parcala(String s) {
    final out = <(String, Uri?)>[];
    var i = 0;
    for (final m in _desen.allMatches(s)) {
      var ham = m.group(0)!;
      // Cümle sonundaki noktalama bağlantıya dahil edilmez
      final son = RegExp(r'[.,;:!?)\]»"]+$').firstMatch(ham);
      final kuyruk = son?.group(0) ?? '';
      ham = ham.substring(0, ham.length - kuyruk.length);
      if (m.start > i) out.add((s.substring(i, m.start), null));
      final uri = Uri.tryParse(ham.startsWith('http') ? ham : 'https://$ham');
      out.add((ham, uri != null && uri.host.isNotEmpty ? uri : null));
      if (kuyruk.isNotEmpty) out.add((kuyruk, null));
      i = m.end;
    }
    if (i < s.length) out.add((s.substring(i), null));
    return out;
  }

  static final _desen = RegExp(r'(https?://[^\s<>]+|www\.[^\s<>]+|kiyidanav\.com/[^\s<>]*)', caseSensitive: false);

  @override
  State<LinkliMetin> createState() => _LinkliMetinState();
}

class _LinkliMetinState extends State<LinkliMetin> {
  final List<TapGestureRecognizer> _dokunma = [];

  void _temizle() {
    for (final r in _dokunma) {
      r.dispose();
    }
    _dokunma.clear();
  }

  @override
  void dispose() {
    _temizle();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parcalar = LinkliMetin.parcala(widget.metin);
    if (parcalar.every((p) => p.$2 == null)) return Text(widget.metin, style: widget.stil);
    _temizle();
    final temel = widget.stil ?? DefaultTextStyle.of(context).style;
    return Text.rich(TextSpan(style: temel, children: [
      for (final (yazi, uri) in parcalar)
        if (uri == null)
          TextSpan(text: yazi)
        else
          TextSpan(
            text: yazi,
            style: TextStyle(
                color: widget.linkRengi ?? temel.color,
                decoration: TextDecoration.underline,
                decorationColor: widget.linkRengi ?? temel.color,
                fontWeight: FontWeight.w600),
            recognizer: _tani(uri),
          ),
    ]));
  }

  TapGestureRecognizer _tani(Uri uri) {
    final r = TapGestureRecognizer()..onTap = () => launchUrl(uri, mode: LaunchMode.externalApplication);
    _dokunma.add(r);
    return r;
  }
}
