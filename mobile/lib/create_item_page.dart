import 'location_picker_page.dart';
import 'services/approximate_location.dart';
import 'dart:async';
import 'services/item_draft_store.dart';
import 'design/responsive_form_row.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'item_api.dart';

class CreateItemPage extends StatefulWidget {
  const CreateItemPage({this.api, this.draftStore, super.key});
  final ItemApi? api;
  final ItemDraftStore? draftStore;

  @override
  State<CreateItemPage> createState() => _CreateItemPageState();
}

class _CreateItemPageState extends State<CreateItemPage>
    with WidgetsBindingObserver {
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
  ApproximatePoint? _location;
  String? _categoryError;
  String? _selectedCategoryId;
  String _condition = 'Çok İyi';
  List<XFile> _pickedImages = [];

  PriceSuggestionModel? _suggestion;
  bool _suggesting = false;
  bool _submitting = false;

  ItemDraftStore? _draft;
  Timer? _draftTimer;
  bool _restoringDraft = true;
  bool _allowPop = false;
  bool _leaving = false;
  String? _createdItemId;
  String? _draftMessage;
  Future<void> _saveTail = Future.value();
  late final Future<void> _draftReady;
  List<TextEditingController> get _controllers => [
        _titleCtrl,
        _descCtrl,
        _priceCtrl,
        _depositCtrl,
        _ageCtrl,
        _cityCtrl,
        _districtCtrl
      ];
  Map<String, dynamic> _snapshotDraft() => {
        'title': _titleCtrl.text,
        'description': _descCtrl.text,
        'price': _priceCtrl.text,
        'deposit': _depositCtrl.text,
        'age': _ageCtrl.text,
        'city': _cityCtrl.text,
        'district': _districtCtrl.text,
        'categoryId': _selectedCategoryId,
        'condition': _condition,
        'photos': _pickedImages.map((x) => x.path).toList(),
        'createdItemId': _createdItemId,
        'latitude': _location?.latitude,
        'longitude': _location?.longitude
      };
  Future<void> _restoreDraft() async {
    try {
      final id =
          widget.draftStore == null ? await _api.session.accountId() : null;
      _draft = widget.draftStore ?? (id == null ? null : ItemDraftStore(id));
      final data = await _draft?.load();
      if (!mounted) return;
      if (data != null) {
        final values = [
          'title',
          'description',
          'price',
          'deposit',
          'age',
          'city',
          'district'
        ];
        for (var i = 0; i < values.length; i++) {
          _controllers[i].text = data[values[i]] as String? ?? '';
        }
        final selected = data['categoryId'] as String?;
        _selectedCategoryId =
            _categories.isEmpty || _categories.any((c) => c.id == selected)
                ? selected
                : _categories.first.id;
        final condition = data['condition'] as String?;
        _condition = ['Yeni', 'Çok İyi', 'İyi', 'Orta'].contains(condition)
            ? condition!
            : 'Çok İyi';
        _createdItemId = data['createdItemId'] as String?;
        if (data['latitude'] is num && data['longitude'] is num) {
          _location = ApproximatePoint.fromCoordinates(
              (data['latitude'] as num).toDouble(),
              (data['longitude'] as num).toDouble());
        }
        final photos = <XFile>[];
        for (final path in (data['photos'] as List? ?? []).cast<String>()) {
          if (await File(path).exists()) photos.add(XFile(path));
        }
        if (!mounted) return;
        _pickedImages = photos;
        _draftMessage = 'Kaydedilmiş taslağın yüklendi.';
      }
    } catch (_) {
      _draftMessage =
          'Taslak yüklenemedi. Yeni bilgilerin bu cihazda kaydedilmesi için tekrar dene.';
    } finally {
      if (mounted) setState(() => _restoringDraft = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _draftTimer?.cancel();
      unawaited(_saveDraft());
    }
  }

  void _draftChanged() {
    if (_restoringDraft || _draft == null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_saveDraft());
    });
  }

  Future<bool> _saveDraft() async {
    if (_restoringDraft) return true;
    final store = _draft;
    if (store == null) {
      return _titleCtrl.text.isEmpty &&
          _descCtrl.text.isEmpty &&
          _pickedImages.isEmpty;
    }
    final data = _snapshotDraft();
    final next = _saveTail.catchError((_) {}).then((_) => store.save(data));
    _saveTail = next;
    try {
      await next;
      if (mounted) {
        setState(() => _draftMessage = 'Taslak bu cihazda kaydedildi.');
      }
      return true;
    } catch (_) {
      if (mounted) {
        setState(() => _draftMessage = 'Taslak kaydedilemedi. Tekrar dene.');
      }
      return false;
    }
  }

  Future<void> _leaveWithDraft() async {
    if (_leaving || _submitting) return;
    _leaving = true;
    _draftTimer?.cancel();
    final saved = await _saveDraft();
    if (!mounted) return;
    if (!saved) {
      _leaving = false;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Taslak kaydedilemedi. Kaydet düğmesiyle tekrar dene.')));
      return;
    }
    setState(() => _allowPop = true);
    Navigator.pop(context);
  }

  Future<void> _discardDraft() async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Taslak silinsin mi?'),
                content: const Text(
                    'Bu cihazdaki kaydedilmiş form ve taslak fotoğraf kopyaları silinir. Yayınlanmış ilanlar değişmez.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Taslağı sil'))
                ]));
    if (confirmed != true || !mounted) return;
    _draftTimer?.cancel();
    await _saveTail.catchError((_) {});
    await _draft?.clear();
    if (!mounted) return;
    _restoringDraft = true;
    for (final c in _controllers) {
      c.clear();
    }
    _depositCtrl.text = '250';
    _ageCtrl.text = '6';
    setState(() {
      _pickedImages = [];
      _createdItemId = null;
      _suggestion = null;
      _draftMessage = null;
      _restoringDraft = false;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCategories();
    for (final controller in _controllers) {
      controller.addListener(_draftChanged);
    }
    _draftReady = _restoreDraft();
  }

  Future<void> _loadCategories() async {
    setState(() => _categoryError = null);
    try {
      final cats = await _api.getCategories();
      if (!mounted) return;
      setState(() {
        _categories = cats;
        if (cats.isNotEmpty && !cats.any((c) => c.id == _selectedCategoryId)) {
          _selectedCategoryId = cats.first.id;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _categoryError =
            'Kategoriler yüklenemedi. İnternet ve sunucu bağlantısını kontrol et.');
      }
    }
  }

  Future<void> _pickImages() async {
    try {
      final files = await _picker.pickMultiImage(imageQuality: 85);
      if (files.isEmpty || !mounted) return;
      await _draftReady;
      final remaining = 5 - _pickedImages.length;
      if (remaining <= 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('En fazla 5 fotoğraf ekleyebilirsin.')));
        }
        return;
      }
      final chosen = files.take(remaining).toList();
      final paths =
          await _draft?.copyPhotos(chosen.map((f) => f.path).toList()) ??
              chosen.map((f) => f.path).toList();
      if (!mounted) return;
      setState(
          () => _pickedImages = [..._pickedImages, ...paths.map(XFile.new)]);
      await _saveDraft();
      if (files.length > remaining && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('İlk 5 fotoğraf saklandı.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Fotoğraflar taslağa kopyalanamadı. Tekrar dene.')));
      }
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
      final created = _createdItemId == null
          ? await _api.createItem(
              categoryId: _selectedCategoryId!,
              title: title,
              description: _descCtrl.text.trim(),
              dailyPrice: price,
              depositAmount: deposit,
              condition: _condition,
              ageInMonths: int.tryParse(_ageCtrl.text.trim()),
              city: _cityCtrl.text.trim(),
              district: _districtCtrl.text.trim(),
            )
          : await _api.updateItem(
              id: _createdItemId!,
              categoryId: _selectedCategoryId!,
              title: title,
              description: _descCtrl.text.trim(),
              dailyPrice: price,
              depositAmount: deposit,
              condition: _condition,
              ageInMonths: int.tryParse(_ageCtrl.text.trim()),
              city: _cityCtrl.text.trim(),
              district: _districtCtrl.text.trim(),
              isActive: true);
      _createdItemId = created.id;
      await _saveDraft();
      if (_location != null) {
        await _api.setApproximateLocation(created.id, _location);
      }
      if (_pickedImages.isNotEmpty && created.imageUrls.isEmpty) {
        await _api.uploadImages(
            created.id, _pickedImages.map((f) => f.path).toList());
      }
      _draftTimer?.cancel();
      await _saveTail.catchError((_) {});
      await _draft?.clear();
      _restoringDraft = true;

      if (!mounted) return;
      _titleCtrl.clear();
      _descCtrl.clear();
      _priceCtrl.clear();
      setState(() {
        _pickedImages = [];
        _suggestion = null;
        _submitting = false;
        _createdItemId = null;
        _location = null;
        _draftMessage = null;
        _restoringDraft = false;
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
    WidgetsBinding.instance.removeObserver(this);
    _draftTimer?.cancel();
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
    return PopScope(
        canPop: _allowPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_leaveWithDraft());
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Yeni Eşya İlanı Ekle'), actions: [
            IconButton(
                tooltip: 'Taslağı kaydet',
                onPressed:
                    _submitting || _restoringDraft ? null : () => _saveDraft(),
                icon: const Icon(Icons.save_outlined)),
            IconButton(
                tooltip: 'Taslağı sil',
                onPressed:
                    _submitting || _restoringDraft ? null : _discardDraft,
                icon: const Icon(Icons.delete_sweep_outlined))
          ]),
          body: _restoringDraft
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(_draftMessage ??
                                'Formun bu cihazda taslak olarak saklanır.'))),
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
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (v) {
                        setState(() => _selectedCategoryId = v);
                        _draftChanged();
                      },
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
                    ResponsiveFormRow(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _condition,
                            decoration: const InputDecoration(
                                labelText: 'Kondisyon',
                                border: OutlineInputBorder()),
                            items: const ['Yeni', 'Çok İyi', 'İyi', 'Orta']
                                .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis)))
                                .toList(),
                            onChanged: (v) {
                              setState(() => _condition = v ?? 'İyi');
                              _draftChanged();
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _ageCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Kullanım (ay)',
                                border: OutlineInputBorder()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Günlük ücret (₺)'),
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
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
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
                          labelText: 'Depozito Tutarı (₺)',
                          border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    ResponsiveFormRow(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _cityCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Şehir',
                                border: OutlineInputBorder()),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _districtCtrl,
                            decoration: const InputDecoration(
                                labelText: 'İlçe',
                                border: OutlineInputBorder()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    LocationField(
                        value: _location,
                        enabled: !_submitting,
                        onChanged: (value) {
                          setState(() => _location = value);
                          _draftChanged();
                        }),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _pickImages,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                          'Fotoğraf Ekle (${_pickedImages.length} seçildi)'),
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
                                  onTap: () {
                                    setState(() => _pickedImages.removeAt(idx));
                                    _draftChanged();
                                  },
                                  child: const CircleAvatar(
                                      radius: 11,
                                      child: Icon(Icons.close, size: 14)),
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
        ));
  }
}
