import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _suggestions = [
    'LRF kamış', 'shore jig', 'spin makine', 'PE misina', 'kafa lambası', 'baby jig'
  ];
  static const _sorts = {
    'new': 'En yeniler',
    'price_asc': 'Fiyat: düşükten yükseğe',
    'price_desc': 'Fiyat: yüksekten düşüğe',
    'name': 'Ada göre (A-Z)',
  };

  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  final List<ProductCard> _items = [];
  int _page = 0;
  bool _hasMore = false;
  bool _loading = false;
  String? _error;
  int _token = 0; // eski isteklerin sonucu yenisini ezmesin

  // 1.23.0: arama filtresi (sitedeki arama sayfası gibi: kategori, marka, renk, fiyat, stok)
  String _sort = 'new';
  KategoriFiltre? _secenek; // seçenekler arama kelimesine göre gelir; kelime değişince sıfırlanır
  String _secenekQ = '';
  bool _secenekYukleniyor = false;
  int _kategori = 0;
  final Set<int> _marka = {};
  final Set<int> _renk = {};
  RangeValues? _fiyat;
  bool _stok = false;

  int get _filtreSayisi =>
      (_kategori > 0 ? 1 : 0) + _marka.length + _renk.length + (_fiyat != null ? 1 : 0) + (_stok ? 1 : 0);

  Map<String, String> get _filtre => {
        if (_marka.isNotEmpty) 'marka': _marka.join(','),
        if (_renk.isNotEmpty) 'renk': _renk.join(','),
        if (_fiyat != null) 'min': '${_fiyat!.start.round()}',
        if (_fiyat != null) 'max': '${_fiyat!.end.round()}',
        if (_stok) 'stok': '1',
      };

  bool get _filtreAcik => !Api.demo && Api.config.features.kategoriFiltre;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _run(v));
  }

  void _filtreleriSifirla() {
    _kategori = 0;
    _marka.clear();
    _renk.clear();
    _fiyat = null;
    _stok = false;
  }

  Future<void> _run(String v, {bool more = false}) async {
    final q = v.trim();
    if (!more) {
      setState(() {
        // Yeni kelime: önceki aramanın filtre seçenekleri ve seçimleri geçersiz
        if (q != _query) {
          _filtreleriSifirla();
          _secenek = null;
          _secenekQ = '';
        }
        _query = q;
        _items.clear();
        _page = 0;
        _hasMore = false;
        _error = null;
      });
    }
    if (q.length < 2) return;
    final token = ++_token;
    setState(() => _loading = true);
    try {
      final r = await Api.search(q,
          page: _page + 1, category: _kategori, sort: _sort == 'new' ? null : _sort, filtre: _filtre);
      if (!mounted || token != _token) return;
      setState(() {
        _items.addAll(r.items);
        _page = r.page;
        _hasMore = r.hasMore;
      });
    } catch (e) {
      if (mounted && token == _token) setState(() => _error = e.toString());
    } finally {
      if (mounted && token == _token) setState(() => _loading = false);
    }
  }

  /// Filtre ya da sıralama değişti: aynı kelimeyle baştan ara (sayfalama korunur)
  void _yeniden() {
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = false;
      _error = null;
    });
    _run(_query, more: true);
  }

  void _changeSort(String s) {
    if (s == _sort) return;
    setState(() => _sort = s);
    if (_query.length >= 2) _yeniden();
  }

  Future<void> _filtreAc() async {
    final q = _query;
    if (q.length < 2 || _secenekYukleniyor) return;
    if (_secenek == null || _secenekQ != q) {
      setState(() => _secenekYukleniyor = true);
      try {
        final s = await Api.aramaFiltreleri(q);
        if (!mounted) return;
        _secenek = s;
        _secenekQ = q;
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        return;
      } finally {
        if (mounted) setState(() => _secenekYukleniyor = false);
      }
    }
    if (!mounted || _query != q) return;
    final f = _secenek!;
    // "1", "2" gibi yalnız sayı olan renk adları seçenek değil
    final renkler = f.renkler.where((r) => !RegExp(r'^\s*\d+\s*$').hasMatch(r.ad)).toList();
    var kategori = _kategori;
    final marka = {..._marka}, renk = {..._renk};
    var stok = _stok;
    final aralikVar = f.fiyatMax > f.fiyatMin;
    final enAz = f.fiyatMin.toDouble(), enCok = f.fiyatMax.toDouble();
    var fiyat = _fiyat ?? RangeValues(enAz, enCok);
    if (aralikVar) {
      fiyat = RangeValues(fiyat.start.clamp(enAz, enCok), fiyat.end.clamp(enAz, enCok));
    }
    final uygula = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          maxChildSize: 0.95,
          builder: (ctx, kaydir) => ListView(controller: kaydir, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            Row(children: [
              const Expanded(child: Text('Filtrele', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
              TextButton(
                onPressed: () => ss(() {
                  kategori = 0;
                  marka.clear();
                  renk.clear();
                  stok = false;
                  fiyat = RangeValues(enAz, enCok);
                }),
                child: const Text('Temizle'),
              ),
            ]),
            Text('"$q" araması', style: const TextStyle(color: Colors.black54)),
            if (f.kategoriler.isNotEmpty) ...[
              const _Baslik('Kategori'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final c in f.kategoriler)
                  ChoiceChip(
                    label: Text('${c.ad} (${c.n})'),
                    selected: kategori == c.id,
                    selectedColor: Tide.somon,
                    onSelected: (v) => ss(() => kategori = v ? c.id : 0),
                  ),
              ]),
            ],
            if (f.markalar.isNotEmpty) ...[
              const _Baslik('Marka'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in f.markalar)
                  FilterChip(
                    label: Text('${m.ad} (${m.n})'),
                    selected: marka.contains(m.id),
                    selectedColor: Tide.somon,
                    onSelected: (v) => ss(() => v ? marka.add(m.id) : marka.remove(m.id)),
                  ),
              ]),
            ],
            if (renkler.isNotEmpty) ...[
              const _Baslik('Renk'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in renkler)
                  FilterChip(
                    label: Text('${m.ad} (${m.n})'),
                    selected: renk.contains(m.id),
                    selectedColor: Tide.somon,
                    onSelected: (v) => ss(() => v ? renk.add(m.id) : renk.remove(m.id)),
                  ),
              ]),
            ],
            if (aralikVar) ...[
              _Baslik('Fiyat: ${fiyat.start.round()} – ${fiyat.end.round()} TL'),
              RangeSlider(
                values: fiyat,
                min: enAz,
                max: enCok,
                divisions: 50,
                activeColor: Tide.turuncu,
                onChanged: (v) => ss(() => fiyat = v),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sadece stokta olanlar', style: TextStyle(fontWeight: FontWeight.w700)),
              value: stok,
              onChanged: (v) => ss(() => stok = v),
            ),
            const SizedBox(height: 8),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Tide.turuncu, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Sonuçları göster'),
            ),
          ]),
        ),
      ),
    );
    if (uygula != true || !mounted || _query != q) return;
    setState(() {
      _kategori = kategori;
      _marka
        ..clear()
        ..addAll(marka);
      _renk
        ..clear()
        ..addAll(renk);
      _stok = stok;
      final tam = !aralikVar || (fiyat.start <= enAz && fiyat.end >= enCok);
      _fiyat = tam ? null : fiyat;
    });
    _yeniden();
  }

  Widget _araclar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        child: Row(children: [
          Expanded(
            child: Text(
              _filtreSayisi > 0 ? '$_filtreSayisi filtre uygulandı' : 'Sonuçları daralt',
              style: TextStyle(fontWeight: FontWeight.w700, color: _filtreSayisi > 0 ? Tide.zeytinKoyu : Colors.black54),
            ),
          ),
          if (_filtreSayisi > 0)
            TextButton(
              onPressed: () {
                setState(_filtreleriSifirla);
                _yeniden();
              },
              child: const Text('Temizle'),
            ),
          if (_filtreAcik)
            _secenekYukleniyor
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Tide.derin)),
                  )
                : IconButton(
                    tooltip: 'Filtrele',
                    onPressed: _filtreAc,
                    icon: Badge(
                      isLabelVisible: _filtreSayisi > 0,
                      label: Text('$_filtreSayisi'),
                      backgroundColor: Tide.turuncu,
                      child: const Icon(Icons.tune),
                    ),
                  ),
          PopupMenuButton<String>(
            tooltip: 'Sırala',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: _changeSort,
            itemBuilder: (_) => _sorts.entries.map((e) => PopupMenuItem(value: e.key, child: Text(e.value))).toList(),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _ctrl,
                onChanged: _onChanged,
                onSubmitted: _run,
                textInputAction: TextInputAction.search,
                maxLength: 64,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Ürün, marka veya model ara',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _ctrl.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Temizle',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _ctrl.clear();
                            _run('');
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          if (_query.length < 2)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _suggestions
                      .map((s) => ActionChip(
                            label: Text(s),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFD3DEDB)),
                            onPressed: () {
                              _ctrl.text = s;
                              _run(s);
                            },
                          ))
                      .toList(),
                ),
              ),
            )
          else ...[
            if (Api.demo) const SliverToBoxAdapter(child: DemoBanner()),
            if (!Api.demo) SliverToBoxAdapter(child: _araclar()),
            if (_items.isEmpty && !_loading && _error == null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _filtreSayisi > 0
                    ? const MessageView(
                        icon: Icons.filter_alt_off_outlined,
                        title: 'Bu filtreyle ürün yok',
                        body: 'Filtreyi gevşetip tekrar dene.',
                      )
                    : MessageView(
                        icon: Icons.search_off,
                        title: '"$_query" için sonuç yok',
                        body: 'Daha kısa bir kelime veya marka adıyla dene.',
                      ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ProductGrid(_items),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: _loading
                      ? const CircularProgressIndicator(color: Tide.derin)
                      : _error != null
                          ? Text(_error!, textAlign: TextAlign.center)
                          : _hasMore
                              ? OutlinedButton(
                                  onPressed: () => _run(_query, more: true),
                                  child: const Text('Daha fazla göster'))
                              : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Baslik extends StatelessWidget {
  final String t;
  const _Baslik(this.t);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800, color: Tide.zeytinKoyu)),
      );
}
