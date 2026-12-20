import 'package:flutter/material.dart';
import 'item_api.dart';
import 'item_detail_page.dart';

class ItemExplorePage extends StatefulWidget {
  const ItemExplorePage(
      {this.api,
      this.initialKeyword = '',
      this.openFilters = false,
      super.key});
  final String initialKeyword;
  final bool openFilters;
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cats = await _api.getCategories();
      final list = await _api.searchItems(
          keyword: _searchCtrl.text,
          categoryId: _selectedCategoryId,
          city: _cityFilter,
          minPrice: _minPrice,
          maxPrice: _maxPrice,
          startDate: _dateRange?.start,
          endDate: _dateRange?.end,
          sortBy: _sortBy);
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error =
            'İlanlar yüklenemedi. Bağlantınızı kontrol edip yeniden deneyin.';
        _loading = false;
      });
    }
  }

  Future<void> _applySearch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.searchItems(
        keyword: _searchCtrl.text,
        categoryId: _selectedCategoryId,
        minPrice: _minPrice,
        maxPrice: _maxPrice,
        city: _cityFilter,
        startDate: _dateRange?.start,
        endDate: _dateRange?.end,
        sortBy: _sortBy,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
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
                    labelText: 'Şehir veya İlçe (ör. Erzurum)',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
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
                  initialValue: tempSort,
                  decoration: const InputDecoration(
                      labelText: 'Sıralama', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Varsayılan')),
                    DropdownMenuItem(
                        value: 'price_asc',
                        child: Text('Fiyat: Düşükten Yükseğe')),
                    DropdownMenuItem(
                        value: 'price_desc',
                        child: Text('Fiyat: Yüksekten Düşüğe')),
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
      body: Column(
        children: [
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
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          SizedBox(
            height: 44,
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
          const SizedBox(height: 8),
          Expanded(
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
                              if (crossAxisCount == 1) {
                                return ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _items.length,
                                  itemBuilder: (ctx, idx) => Padding(
                                    padding: const EdgeInsets.only(bottom: 14),
                                    child: _buildItemCard(_items[idx]),
                                  ),
                                );
                              }
                              return GridView.builder(
                                padding: const EdgeInsets.all(16),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent:
                                      (width / crossAxisCount) * 0.75 + 125,
                                ),
                                itemCount: _items.length,
                                itemBuilder: (ctx, idx) =>
                                    _buildItemCard(_items[idx]),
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
                  Row(
                    children: [
                      Flexible(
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
            Text(categoryName),
          ],
        ),
      ),
    );
  }
}
