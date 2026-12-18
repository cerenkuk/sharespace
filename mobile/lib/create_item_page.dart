import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'item_api.dart';

class CreateItemPage extends StatefulWidget {
  const CreateItemPage({this.api, super.key});
  final ItemApi? api;

  @override
  State<CreateItemPage> createState() => _CreateItemPageState();
}

class _CreateItemPageState extends State<CreateItemPage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  final ImagePicker _picker = ImagePicker();

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();
  final TextEditingController _depositCtrl = TextEditingController(text: '250');
  final TextEditingController _ageCtrl = TextEditingController(text: '6');
  final TextEditingController _cityCtrl =
      TextEditingController(text: 'Erzurum');
  final TextEditingController _districtCtrl =
      TextEditingController(text: 'Yakutiye');

  List<CategoryModel> _categories = [];
  String? _categoryError;
  String? _selectedCategoryId;
  String _condition = 'Çok İyi';
  List<XFile> _pickedImages = [];

  PriceSuggestionModel? _suggestion;
  bool _suggesting = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() => _categoryError = null);
    try {
      final cats = await _api.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        if (cats.isNotEmpty) _selectedCategoryId = cats.first.id;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _categoryError =
            'Kategoriler yüklenemedi. İnternet ve sunucu bağlantısını kontrol et.');
      }
    }
  }

  Future<void> _pickImages() async {
    final files = await _picker.pickMultiImage(imageQuality: 85);
    if (files.isNotEmpty && mounted) {
      setState(() => _pickedImages = [..._pickedImages, ...files]);
    }
  }

  Future<void> _getPriceSuggestion() async {
    if (_selectedCategoryId == null || _suggesting) return;
    setState(() => _suggesting = true);
    try {
      final res = await _api.suggestPrice(
        categoryId: _selectedCategoryId!,
        condition: _condition,
        ageInMonths: int.tryParse(_ageCtrl.text.trim()),
      );
      if (!mounted) return;
      setState(() {
        _suggestion = res;
        _priceCtrl.text = res.suggestedDailyPrice.toStringAsFixed(0);
        _suggesting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _suggesting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Fiyat önerisi alınamadı.')),
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final title = _titleCtrl.text.trim();
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final deposit = double.tryParse(_depositCtrl.text.trim()) ?? 0;

    if (_selectedCategoryId == null || title.isEmpty || price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Kategori, başlık ve geçerli günlük ücret zorunludur.')),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await _api.createItem(
        categoryId: _selectedCategoryId!,
        title: title,
        description: _descCtrl.text.trim(),
        dailyPrice: price,
        depositAmount: deposit,
        condition: _condition,
        ageInMonths: int.tryParse(_ageCtrl.text.trim()),
        city: _cityCtrl.text.trim(),
        district: _districtCtrl.text.trim(),
      );

      if (_pickedImages.isNotEmpty) {
        await _api.uploadImages(
            created.id, _pickedImages.map((f) => f.path).toList());
      }

      if (!mounted) return;
      _titleCtrl.clear();
      _descCtrl.clear();
      _priceCtrl.clear();
      setState(() {
        _pickedImages = [];
        _suggestion = null;
        _submitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('İlanınız başarıyla yayınlandı!')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('İlan kaydedilemedi: $e')),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _titleCtrl,
      _descCtrl,
      _priceCtrl,
      _depositCtrl,
      _ageCtrl,
      _cityCtrl,
      _districtCtrl
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yeni Eşya İlanı Ekle')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_categoryError != null)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Text(_categoryError!),
                      TextButton(
                          onPressed: _loadCategories,
                          child: const Text('Yeniden dene'))
                    ]))),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _selectedCategoryId,
            decoration: const InputDecoration(
                labelText: 'Kategori', border: OutlineInputBorder()),
            items: _categories
                .map((c) => DropdownMenuItem(
                    value: c.id,
                    child: Text(c.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) => setState(() => _selectedCategoryId = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Eşya başlığı',
              hintText: 'Örn. 4 kişilik kamp çadırı',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Açıklama',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _condition,
                  decoration: const InputDecoration(
                      labelText: 'Kondisyon', border: OutlineInputBorder()),
                  items: const ['Yeni', 'Çok İyi', 'İyi', 'Orta']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _condition = v ?? 'İyi'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _ageCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Kullanım (ay)', border: OutlineInputBorder()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _priceCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Günlük ücret (₺)'),
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: _suggesting ? null : _getPriceSuggestion,
            icon: _suggesting
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome_rounded),
            label: const Text('Akıllı fiyat önerisi al'),
          ),
          if (_suggestion != null) ...[
            const SizedBox(height: 10),
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Önerilen Aralık: ${_suggestion!.minDailyPrice.toStringAsFixed(0)} ₺ - ${_suggestion!.maxDailyPrice.toStringAsFixed(0)} ₺ / gün',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(_suggestion!.explanation,
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _depositCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Depozito Tutarı (₺)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cityCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Şehir', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _districtCtrl,
                  decoration: const InputDecoration(
                      labelText: 'İlçe', border: OutlineInputBorder()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _pickImages,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text('Fotoğraf Ekle (${_pickedImages.length} seçildi)'),
          ),
          if (_pickedImages.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 90,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _pickedImages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(_pickedImages[idx].path),
                        width: 90,
                        height: 90,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: InkWell(
                        onTap: () =>
                            setState(() => _pickedImages.removeAt(idx)),
                        child: const CircleAvatar(
                            radius: 11, child: Icon(Icons.close, size: 14)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.publish),
            label: const Text('İlanı Yayınla'),
          ),
        ],
      ),
    );
  }
}
