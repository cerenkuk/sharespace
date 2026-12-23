import 'nearby_items_map.dart';
import 'design/responsive_form_row.dart';
import 'location_picker_page.dart';
import 'services/approximate_location.dart';
import 'package:flutter/material.dart';
import 'item_api.dart';
import 'item_detail_page.dart';

class ItemExplorePage extends StatefulWidget {
  const ItemExplorePage(
      {this.api,
      this.initialKeyword = '',
      this.openFilters = false,
      this.initialMap = false,
      this.locationService,
      this.renderMapTiles = true,
      super.key});
  final String initialKeyword;
  final bool openFilters;
  final bool initialMap;
  final ApproximateLocationService? locationService;
  final bool renderMapTiles;
  final ItemApi? api;

  @override
  State<ItemExplorePage> createState() => _ItemExplorePageState();
}

class _ItemExplorePageState extends State<ItemExplorePage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  final TextEditingController _searchCtrl = TextEditingController();

  List<CategoryModel> _categories = [];
  List<ItemSummaryModel> _items = [];
  bool _loading = true;
  String? _error;

  String? _selectedCategoryId;
  String? _cityFilter;
  double? _minPrice;
  double? _maxPrice;
  DateTimeRange? _dateRange;
  String _sortBy = '';
  late bool _mapMode = widget.initialMap;
  ApproximatePoint? _origin;
  double _radiusKm = 10;
  bool _locating = false;
  String? _locationError;
  int _queryVersion = 0;

  Future<List<ItemSummaryModel>> _query() => _origin == null
      ? _api.searchItems(
          keyword: _searchCtrl.text,
          categoryId: _selectedCategoryId,
          city: _cityFilter,
          minPrice: _minPrice,
          maxPrice: _maxPrice,
          startDate: _dateRange?.start,
          endDate: _dateRange?.end,
          sortBy: _sortBy)
      : _api.nearbyItems(
          point: _origin!,
          radiusKm: _radiusKm,
          keyword: _searchCtrl.text,
          categoryId: _selectedCategoryId,
          city: _cityFilter,
          minPrice: _minPrice,
          maxPrice: _maxPrice,
          startDate: _dateRange?.start,
          endDate: _dateRange?.end,
          sortBy: _sortBy);

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final point = await requestApproximateLocation(
          context, widget.locationService ?? ApproximateLocationService());
      if (!mounted || point == null) return;
      setState(() => _origin = point);
      await _applySearch();
    } catch (e) {
      if (mounted) {
        setState(() =>
            _locationError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openItem(ItemSummaryModel item) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => ItemDetailPage(itemId: item.id, api: _api)));
    if (mounted) await _applySearch();
  }

  @override
  void initState() {
    super.initState();
    _searchCtrl.text = widget.initialKeyword;
    _loadInitial();
    if (widget.openFilters) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openFilterSheet();
      });
    }
  }

  Future<void> _loadInitial() async {
    final version = ++_queryVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cats = await _api.getCategories();
      final list = await _query();
      if (!mounted || version != _queryVersion) return;
      setState(() {
        _categories = cats;
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || version != _queryVersion) return;
      setState(() {
        _error =
            'İlanlar yüklenemedi. Bağlantınızı kontrol edip yeniden deneyin.';
        _loading = false;
      });
    }
  }

  Future<void> _applySearch() async {
    final version = ++_queryVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _query();
      if (!mounted || version != _queryVersion) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || version != _queryVersion) return;
      setState(() {
        _error = 'Arama sırasında hata oluştu.';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openFilterSheet() {
    final cityCtrl = TextEditingController(text: _cityFilter ?? '');
    final minCtrl =
        TextEditingController(text: _minPrice?.toStringAsFixed(0) ?? '');
    final maxCtrl =
        TextEditingController(text: _maxPrice?.toStringAsFixed(0) ?? '');
    DateTimeRange? tempRange = _dateRange;
    String tempSort = _sortBy;
    String? filterError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Gelişmiş Filtreleme',
                    style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                TextField(
                  controller: cityCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Şehir / ilçe',
                    hintText: 'Örn. Erzurum',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ResponsiveFormRow(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Min Fiyat (₺)',
                            border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: maxCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Max Fiyat (₺)',
                            border: OutlineInputBorder()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final now = DateUtils.dateOnly(DateTime.now());
                    final picked = await showDateRangePicker(
                      context: ctx,
                      firstDate: now,
                      lastDate: DateTime(now.year + 1),
                      initialDateRange: tempRange,
                    );
                    if (picked != null) setModalState(() => tempRange = picked);
                  },
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    tempRange == null
                        ? 'Müsaitlik Tarih Aralığı Seç'
                        : '${tempRange!.start.day}.${tempRange!.start.month} - ${tempRange!.end.day}.${tempRange!.end.month} Müsait',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: tempSort,
                  decoration: const InputDecoration(
                      labelText: 'Sıralama', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Varsayılan')),
                    DropdownMenuItem(
                        value: 'price_asc',
                        child: Text('Fiyat: Düşükten Yükseğe',
                            maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(
                        value: 'price_desc',
                        child: Text('Fiyat: Yüksekten Düşüğe',
                            maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setModalState(() => tempSort = v ?? ''),
                ),
                if (filterError != null)
                  Text(filterError!,
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _cityFilter = null;
                            _minPrice = null;
                            _maxPrice = null;
                            _dateRange = null;
                            _sortBy = '';
                          });
                          Navigator.pop(ctx);
                          _applySearch();
                        },
                        child: const Text('Temizle'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          final min = double.tryParse(
                              minCtrl.text.trim().replaceAll(',', '.'));
                          final max = double.tryParse(
                              maxCtrl.text.trim().replaceAll(',', '.'));
                          if ((minCtrl.text.trim().isNotEmpty &&
                                  (min == null || !min.isFinite || min < 0)) ||
                              (maxCtrl.text.trim().isNotEmpty &&
                                  (max == null || !max.isFinite || max < 0)) ||
                              (min != null && max != null && min > max)) {
                            setModalState(() => filterError =
                                'Geçerli bir fiyat aralığı girin. Min fiyat max fiyattan büyük olamaz.');
                            return;
                          }
                          setState(() {
                            _cityFilter = cityCtrl.text.trim().isEmpty
                                ? null
                                : cityCtrl.text.trim();
                            _minPrice = min;
                            _maxPrice = max;
                            _dateRange = tempRange;
                            _sortBy = tempSort;
                          });
                          Navigator.pop(ctx);
                          _applySearch();
                        },
                        child: const Text('Uygula'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ShareSpace · Keşfet'),
        actions: [
          IconButton(
              tooltip: 'Filtrele',
              icon: const Icon(Icons.tune),
              onPressed: _openFilterSheet),
          IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _loadInitial),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
              child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applySearch(),
                decoration: InputDecoration(
                  hintText: 'Çadır, matkap, kamera, projeksiyon ara...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: _applySearch),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            SizedBox(
              height: 44 * MediaQuery.textScalerOf(context).scale(1),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      label: const Text('Tümü'),
                      selected: _selectedCategoryId == null,
                      onSelected: (_) {
                        setState(() => _selectedCategoryId = null);
                        _applySearch();
                      },
                    ),
                  ),
                  ..._categories.map(
                    (c) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilterChip(
                        label: Text(c.name),
                        selected: _selectedCategoryId == c.id,
                        onSelected: (_) {
                          setState(() => _selectedCategoryId = c.id);
                          _applySearch();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                                value: false,
                                icon: Icon(Icons.view_list_outlined),
                                label: Text('Liste')),
                            ButtonSegment(
                                value: true,
                                icon: Icon(Icons.map_outlined),
                                label: Text('Harita'))
                          ],
                          selected: {
                            _mapMode
                          },
                          onSelectionChanged: (value) =>
                              setState(() => _mapMode = value.single)),
                      OutlinedButton.icon(
                          onPressed: _locating ? null : _locate,
                          icon: const Icon(Icons.near_me_outlined),
                          label: Text(_locating
                              ? 'Konum alınıyor…'
                              : 'Yakınımdaki ilanlar')),
                      if (_origin != null) ...[
                        DropdownButton<double>(
                            value: _radiusKm,
                            items: [5.0, 10.0, 25.0, 50.0]
                                .map((r) => DropdownMenuItem(
                                    value: r, child: Text('${r.toInt()} km')))
                                .toList(),
                            onChanged: (r) {
                              if (r != null) {
                                setState(() => _radiusKm = r);
                                _applySearch();
                              }
                            }),
                        ActionChip(
                            label: const Text('Konumu temizle'),
                            onPressed: () {
                              setState(() => _origin = null);
                              _applySearch();
                            }),
                      ],
                    ])),
            if (_locationError != null)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(_locationError!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: 8),
          ])),
          SliverToBoxAdapter(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              FilledButton(
                                  onPressed: _loadInitial,
                                  child: const Text('Tekrar Dene')),
                            ],
                          ),
                        ),
                      )
                    : _mapMode
                        ? SizedBox(
                            height:
                                520 * MediaQuery.textScalerOf(context).scale(1),
                            child: NearbyItemsMap(
                                items: _items,
                                imageUrl: _api.resolveImageUrl,
                                origin: _origin,
                                onOpen: _openItem,
                                renderTiles: widget.renderMapTiles))
                        : _items.isEmpty
                            ? const Center(
                                child: Text(
                                  'Kriterlere uygun ilan bulunamadı.\nYeni ilan ekleyerek başlayabilirsiniz!',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final width = constraints.maxWidth;
                                  final crossAxisCount = width >= 1100
                                      ? 3
                                      : width >= 680
                                          ? 2
                                          : 1;
                                  final cardWidth =
                                      (width - 32 - (crossAxisCount - 1) * 16) /
                                          crossAxisCount;
                                  return Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Wrap(
                                        spacing: 16,
                                        runSpacing: 16,
                                        children: [
                                          for (final item in _items)
                                            SizedBox(
                                                width: cardWidth,
                                                child: _buildItemCard(item)),
                                        ]),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemCard(ItemSummaryModel item) {
    final imgUrl = _api.resolveImageUrl(item.primaryImageUrl);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
                builder: (_) => ItemDetailPage(itemId: item.id, api: _api)),
          );
          _applySearch();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: imgUrl.isNotEmpty
                  ? Image.network(
                      imgUrl,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          _placeholderBanner(item.categoryName),
                    )
                  : _placeholderBanner(item.categoryName),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 6,
                    children: [
                      if (item.description.startsWith('[DEMO]'))
                        const Chip(
                            label: Text('Örnek ilan'),
                            visualDensity: VisualDensity.compact),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 200),
                        child: Chip(
                          label: Text(
                            item.categoryName,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Chip(
                        label: Text(item.condition,
                            style: const TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${item.dailyPrice.toStringAsFixed(0)} ₺/gün',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.city} / ${item.district} · Depozito: ${item.depositAmount.toStringAsFixed(0)} ₺',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholderBanner(String categoryName) {
    return Container(
      width: double.infinity,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.inventory_2_outlined, size: 36),
            const SizedBox(height: 4),
            Flexible(
                child: Text(categoryName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}
