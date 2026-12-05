import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'app_state.dart';
import 'meralarim.dart';
import 'sea.dart';
import 'theme.dart';

/// Seçili nokta tüm uygulamada ortak (av raporu da bunu kullanır)
final selectedSpot = ValueNotifier<Spot>(spots[5]); // Kartal
const _spotKey = 'spot_v2';

Future<void> loadSelectedSpot() async {
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getString(_spotKey);
    if (v != null) selectedSpot.value = spotFromKey(v);
  } catch (_) {}
}

Future<void> saveSelectedSpot(Spot s) async {
  selectedSpot.value = s;
  try {
    (await SharedPreferences.getInstance()).setString(_spotKey, spotToKey(s));
  } catch (_) {}
}

class SeaCard extends StatefulWidget {
  /// 1.21: kart kısaltıldı; ayrıntı için Mera Bilgisi sekmesine götürür
  final VoidCallback? onMore;
  const SeaCard({super.key, this.onMore});

  @override
  State<SeaCard> createState() => _SeaCardState();
}

class _SeaCardState extends State<SeaCard> with TickerProviderStateMixin {
  late final AnimationController _blink =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late Side _side = selectedSpot.value.side;
  final Map<Side, List<SpotForecast>> _data = {};
  bool _loading = true;
  bool _failed = false;

  double get _threshold => Api.config.waveThreshold;

  @override
  void initState() {
    super.initState();
    if (!_side.public && !appState.isMember) _side = Side.anadolu;
    _load(_side);
    memberNotifier.addListener(_onMember);
    selectedSpot.addListener(_onSpot);
    Meralarim.liste.addListener(_onMeralarim);
  }

  /// 1.14.0: nokta meran seçilince onun kendi verisi yüklenir (en yakın hazır meranınki değil)
  void _onSpot() {
    final s = selectedSpot.value;
    if (!s.nokta) return;
    if (s.side != _side && (s.side.public || appState.isMember)) {
      setState(() => _side = s.side);
      _load(s.side);
      return;
    }
    final l = _data[_side];
    if (l == null || !l.any((f) => f.spot.ayni(s))) _load(_side);
  }

  void _onMeralarim() {
    _data.clear();
    _load(_side);
  }

  /// Yakadaki nokta meralar (seçili olan dahil) başta, ardından hazır meralar
  List<Spot> _noktalar(Side side) {
    final out = <Spot>[];
    final sel = selectedSpot.value;
    if (sel.nokta && sel.side == side) out.add(sel);
    for (final s in Meralarim.liste.value) {
      if (s.side == side && !out.any((e) => e.ayni(s))) out.add(s);
    }
    return out;
  }

  void _onMember() {
    if (!memberNotifier.value && !_side.public) _switchSide(Side.anadolu);
  }

  Future<void> _load(Side side) async {
    setState(() {
      _loading = !_data.containsKey(side);
      _failed = false;
    });
    try {
      final r = await SeaService.fetchSpots([..._noktalar(side), ...spotsOf(side)]);
      if (!mounted) return;
      setState(() {
        _data[side] = r;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = !_data.containsKey(side);
        _loading = false;
      });
    }
  }

  void _switchSide(Side s) {
    if (s == _side) return;
    setState(() => _side = s);
    if (selectedSpot.value.side != s) saveSelectedSpot(spotsOf(s).first);
    _load(s);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _blink.stop();
    } else {
      if (!_blink.isAnimating) _blink.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    memberNotifier.removeListener(_onMember);
    selectedSpot.removeListener(_onSpot);
    Meralarim.liste.removeListener(_onMeralarim);
    _blink.dispose();
    super.dispose();
  }

  SpotForecast? _current(List<SpotForecast>? list) {
    if (list == null || list.isEmpty) return null;
    final ayni = list.where((e) => e.spot.ayni(selectedSpot.value));
    if (ayni.isNotEmpty) return ayni.first;
    final m = list.where((e) => !e.spot.nokta && e.spot.name == selectedSpot.value.key);
    return m.isNotEmpty ? m.first : list.first;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Spot>(
      valueListenable: selectedSpot,
      builder: (context, spot, _) {
        final list = _data[_side];
        final cur = _current(list);
        final r = cur?.now;
        final high = r != null && !r.strait && r.effectiveWave >= _threshold;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: Tide.derin, borderRadius: BorderRadius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Yaka seçimi (herkese açık İstanbul yakaları)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(children: [
                for (final s in Side.values.where((e) => e.public))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _SideButton(
                        label: s.label,
                        selected: _side == s,
                        onTap: () => _switchSide(s),
                      ),
                    ),
                  ),
              ]),
            ),
            // 1.21: kart yarıya indi — bölge çipleri, dalga şeridi ve kıyı taraması Mera Bilgisi'nde
            InkWell(
              onTap: widget.onMore,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: _loading
                    ? const SizedBox(
                        height: 70,
                        child: Center(
                            child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))))
                    : (_failed || r == null)
                        ? Row(children: [
                            const Expanded(
                                child: Text('Deniz durumu şu an alınamadı.',
                                    style: TextStyle(color: Colors.white, fontSize: 15))),
                            TextButton(
                              onPressed: () => _load(_side),
                              style: TextButton.styleFrom(foregroundColor: Tide.turuncu),
                              child: const Text('Yenile'),
                            ),
                          ])
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.place, color: Color(0xFFBFD6D1), size: 16),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(cur!.spot.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Color(0xFFBFD6D1), fontSize: 13, fontWeight: FontWeight.w700)),
                              ),
                              if (cur.spot.nokta) ...[const SizedBox(width: 6), const NoktaRozeti()],
                              if (high) ...[
                                const SizedBox(width: 8),
                                _BlinkDot(controller: _blink),
                                const SizedBox(width: 4),
                                const Text('Yüksek dalga',
                                    style: TextStyle(color: Color(0xFFFF8A80), fontSize: 12, fontWeight: FontWeight.w700)),
                              ],
                            ]),
                            const SizedBox(height: 4),
                            Text(r.verdict,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 17, height: 1.2, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            Wrap(spacing: 16, runSpacing: 6, children: [
                              _stat('Rüzgâr', '${r.windKmh?.round() ?? '-'} km/s ${r.windFrom}'),
                              if (!r.strait && r.waveM != null) _stat('Dalga', '${r.effectiveWave.toStringAsFixed(1)} m'),
                              if (r.seaC != null) _stat('Su', '${r.seaC!.round()}°'),
                              if (r.airC != null) _stat('Hava', '${r.airC!.round()}°'),
                            ]),
                          ]),
              ),
            ),
            // Dikkat çeken kırmızı yönlendirme şeridi
            Material(
              color: Tide.meraKirmizi,
              child: InkWell(
                onTap: widget.onMore,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(children: [
                    Icon(Icons.set_meal, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Daha fazlası Mera Bilgisi\'nde',
                          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                    ),
                    Icon(Icons.chevron_right, color: Colors.white),
                  ]),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _stat(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF8FB0AA), fontSize: 11.5)),
          const SizedBox(height: 1),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700)),
        ],
      );
}

class _SideButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SideButton({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Tide.turuncu : const Color(0xFF16474F),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: selected ? Colors.white : const Color(0xFFBFD6D1),
                  fontWeight: FontWeight.w700,
                  fontSize: 13)),
        ),
      ),
    );
  }
}

class _BlinkDot extends StatelessWidget {
  final AnimationController controller;
  static const double size = 9;
  const _BlinkDot({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(const Color(0xFFFF1744), const Color(0x33FF1744), controller.value),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFFFF1744).withAlpha((120 * (1 - controller.value)).round()),
                blurRadius: 6,
                spreadRadius: 1),
          ],
        ),
      ),
    );
  }
}

/// 1.14.0: "📌 Nokta meran" rozeti — kullanıcının haritada işaretleyip kaydettiği mera
class NoktaRozeti extends StatelessWidget {
  final bool acik;
  const NoktaRozeti({super.key, this.acik = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: acik ? Tide.somon : const Color(0x33F46C22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Tide.turuncu.withValues(alpha: 0.8)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.push_pin, size: 11, color: Tide.turuncu),
          const SizedBox(width: 3),
          Text(noktaMeraEtiketi,
              style: TextStyle(
                  color: acik ? Tide.zeytinKoyu : Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
        ]),
      );
}
