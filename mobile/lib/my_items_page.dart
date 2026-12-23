import 'location_picker_page.dart';
import 'design/responsive_form_row.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'item_api.dart';
import 'item_detail_page.dart';

class MyItemsPage extends StatefulWidget {
  const MyItemsPage({this.api, super.key});
  final ItemApi? api;

  @override
  State<MyItemsPage> createState() => _MyItemsPageState();
}

class _MyItemsPageState extends State<MyItemsPage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  final ImagePicker _picker = ImagePicker();
  List<ItemSummaryModel> _myItems = [];
  List<CategoryModel> _categories = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.myItems(),
        _api.getCategories(),
      ]);
      final allItems = results[0] as List<ItemSummaryModel>;
      final cats = results[1] as List<CategoryModel>;
      if (!mounted) return;
      setState(() {
        _myItems = allItems;
        _categories = cats;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'İlanlarınız yüklenemedi: $e';
        _loading = false;
      });
    }
  }

  Future<void> _confirmAndDelete(ItemSummaryModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('İlanı Sil'),
        content: Text(
            '"${item.title}" ilanını yayından kaldırmak istediğinize emin misiniz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _api.deleteItem(item.id);
      if (!mounted) return;
      setState(() => _myItems = [
            for (final entry in _myItems)
              if (entry.id != item.id) entry,
          ]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${item.title}" ilanı silindi.')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Silme hatası: $e')),
      );
    }
  }

  Future<void> _openEditDialog(ItemSummaryModel item) async {
    final titleCtrl = TextEditingController(text: item.title);
    final descCtrl = TextEditingController(text: item.description);
    final priceCtrl =
        TextEditingController(text: item.dailyPrice.toStringAsFixed(0));
    final depositCtrl =
        TextEditingController(text: item.depositAmount.toStringAsFixed(0));
    final ageCtrl =
        TextEditingController(text: item.ageInMonths?.toString() ?? '');
    final cityCtrl = TextEditingController(text: item.city);
    final districtCtrl = TextEditingController(text: item.district);

    String selectedCategoryId = item.categoryId;
    if (_categories.isNotEmpty &&
        !_categories.any((c) => c.id == selectedCategoryId)) {
      selectedCategoryId = _categories.first.id;
    }
    const conditions = ['Sıfır Gibi', 'Çok İyi', 'İyi', 'Orta'];
    String selectedCondition =
        conditions.contains(item.condition) ? item.condition : 'İyi';
    bool isActive = item.isActive;
    var location = item.mapPoint;
    var locationChanged = false;
    bool saving = false;
    List<String> pickedPaths = [];
    final existingImageUrl = _api.resolveImageUrl(item.primaryImageUrl);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
          contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          title: const Text('İlanı Düzenle'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: pickedPaths.isNotEmpty
                            ? Image.file(
                                File(pickedPaths.first),
                                width: 72,
                                height: 72,
                                fit: BoxFit.cover,
                              )
                            : existingImageUrl.isNotEmpty
                                ? Image.network(
                                    existingImageUrl,
                                    headers: _api.imageHeaders,
                                    width: 72,
                                    height: 72,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        _placeholderBox(),
                                  )
                                : _placeholderBox(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final files =
                                          await _picker.pickMultiImage();
                                      if (files.isNotEmpty) {
                                        setDialogState(() {
                                          pickedPaths =
                                              files.map((f) => f.path).toList();
                                        });
                                      }
                                    },
                              icon: const Icon(
                                  Icons.add_photo_alternate_outlined),
                              label: const Text('Fotoğraf seç'),
                            ),
                            if (pickedPaths.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${pickedPaths.length} yeni fotoğraf seçildi',
                                  style: Theme.of(ctx)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color:
                                            Theme.of(ctx).colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'İlan Başlığı',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_categories.isNotEmpty)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedCategoryId,
                      decoration: const InputDecoration(
                        labelText: 'Kategori',
                        border: OutlineInputBorder(),
                      ),
                      items: _categories
                          .map((c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(c.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedCategoryId = val);
                        }
                      },
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Açıklama',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ResponsiveFormRow(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: selectedCondition,
                          decoration: const InputDecoration(
                            labelText: 'Kondisyon',
                            border: OutlineInputBorder(),
                          ),
                          items: conditions
                              .map((c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() => selectedCondition = val);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: ageCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Kullanım (ay)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ResponsiveFormRow(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Günlük Ücret (₺)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: depositCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Depozito (₺)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ResponsiveFormRow(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Şehir',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: districtCtrl,
                          decoration: const InputDecoration(
                            labelText: 'İlçe',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LocationField(
                      value: location,
                      enabled: !saving,
                      onChanged: (value) => setDialogState(() {
                            location = value;
                            locationChanged = true;
                          })),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('İlan Yayında (Aktif)'),
                    subtitle:
                        const Text('Kapatırsanız Keşfet akışında gizlenir'),
                    value: isActive,
                    onChanged: (val) => setDialogState(() => isActive = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('İptal'),
            ),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final price = double.tryParse(priceCtrl.text.trim()) ??
                          item.dailyPrice;
                      final deposit =
                          double.tryParse(depositCtrl.text.trim()) ??
                              item.depositAmount;
                      final age = int.tryParse(ageCtrl.text.trim());
                      if (titleCtrl.text.trim().isEmpty) return;

                      setDialogState(() => saving = true);
                      try {
                        await _api.updateItem(
                          id: item.id,
                          categoryId: selectedCategoryId,
                          title: titleCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          dailyPrice: price,
                          depositAmount: deposit,
                          condition: selectedCondition,
                          ageInMonths: age,
                          city: cityCtrl.text.trim(),
                          district: districtCtrl.text.trim(),
                          isActive: isActive,
                        );
                        if (locationChanged) {
                          await _api.setApproximateLocation(item.id, location);
                        }
                        if (pickedPaths.isNotEmpty) {
                          await _api.uploadImages(item.id, pickedPaths);
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('İlan başarıyla güncellendi.')),
                        );
                        await _loadData();
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Güncelleme hatası: $e')),
                        );
                      }
                    },
              icon: saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('İlanlarım'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _loadData,
                        child: const Text('Tekrar dene'),
                      ),
                    ],
                  ),
                )
              : _myItems.isEmpty
                  ? const Center(
                      child: Text(
                        'Henüz yayınladığınız bir ilan yok.\nAna sayfadaki İlan ekle düğmesinden ilk ilanınızı oluşturabilirsiniz.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _myItems.length,
                        itemBuilder: (context, index) {
                          final item = _myItems[index];
                          final imageUrl =
                              _api.resolveImageUrl(item.primaryImageUrl);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ItemDetailPage(
                                        itemId: item.id, api: _api),
                                  ),
                                );
                                _loadData();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: imageUrl.isNotEmpty
                                              ? Image.network(
                                                  imageUrl,
                                                  headers: _api.imageHeaders,
                                                  width: 72,
                                                  height: 72,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      _placeholderBox(),
                                                )
                                              : _placeholderBox(),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${item.categoryName} • ${item.city}/${item.district}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${item.dailyPrice.toStringAsFixed(0)} ₺/gün  |  Depozito: ${item.depositAmount.toStringAsFixed(0)} ₺',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 20),
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _openEditDialog(item),
                                          icon: const Icon(Icons.edit_outlined,
                                              size: 18),
                                          label: const Text('Düzenle'),
                                        ),
                                        const SizedBox(width: 8),
                                        FilledButton.tonalIcon(
                                          style: FilledButton.styleFrom(
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .error,
                                          ),
                                          onPressed: () =>
                                              _confirmAndDelete(item),
                                          icon: const Icon(Icons.delete_outline,
                                              size: 18),
                                          label: const Text('Sil'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }

  Widget _placeholderBox() {
    return Container(
      width: 72,
      height: 72,
      color: Colors.grey.shade200,
      child: const Icon(Icons.inventory_2_outlined, color: Colors.grey),
    );
  }
}
