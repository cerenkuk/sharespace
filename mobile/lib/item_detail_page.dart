import 'create_reservation_page.dart';
import 'reservation_api.dart';
import 'package:flutter/material.dart';
import 'item_api.dart';

class ItemDetailPage extends StatefulWidget {
  const ItemDetailPage({required this.itemId, this.api, super.key});
  final ItemApi? api;

  final String itemId;

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  ItemDetailModel? _item;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await _api.getItemDetail(widget.itemId);
      if (!mounted) return;
      setState(() {
        _item = detail;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'İlan detayları yüklenemedi.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      appBar: AppBar(title: Text(item?.title ?? 'İlan Detayı')),
      bottomNavigationBar: item == null
          ? null
          : SafeArea(
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: item.canReserve
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) => CreateReservationPage(
                                        api: ReservationApi(
                                            baseUrl: _api.baseUrl),
                                        itemId: item.id,
                                        itemName: item.title)))
                            : null,
                        icon: const Icon(Icons.event_available),
                        label: Text(item.canReserve
                            ? 'Kirala (${item.dailyPrice.toStringAsFixed(0)} ₺/gün)'
                            : 'Bu ilan kiralamaya açık değil'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || item == null
              ? Center(child: Text(_error ?? 'Bulunamadı'))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (item.imageUrls.isNotEmpty)
                          AspectRatio(
                            aspectRatio: 16 / 10,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: PageView.builder(
                                itemCount: item.imageUrls.length,
                                itemBuilder: (_, i) => ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.network(
                                    _api.resolveImageUrl(item.imageUrls[i]),
                                    headers: _api.imageHeaders,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Center(
                                        child:
                                            Icon(Icons.broken_image, size: 48)),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Container(
                            height: 180,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Center(
                                child: Icon(Icons.photo_library_outlined,
                                    size: 48)),
                          ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          children: [
                            Chip(label: Text(item.categoryName)),
                            Chip(label: Text('Durum: ${item.condition}')),
                            if (item.ageInMonths != null)
                              Chip(label: Text('${item.ageInMonths} Aylık')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(item.title,
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 6),
                        Text(
                          '${item.city} / ${item.district}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 14),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Column(
                                  children: [
                                    const Text('Günlük Ücret'),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item.dailyPrice.toStringAsFixed(0)} ₺',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                                Column(
                                  children: [
                                    const Text('Depozito'),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item.depositAmount.toStringAsFixed(0)} ₺',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text('Açıklama',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(item.description.isEmpty
                            ? 'Açıklama girilmemiş.'
                            : item.description),
                        const SizedBox(height: 18),
                        Text('Dolu / Kapalı Tarihler',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 6),
                        if (item.unavailableRanges.isEmpty)
                          const Text('Şu an tüm tarihler müsait görünüyor.')
                        else
                          ...item.unavailableRanges.map(
                            (r) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.block, size: 18),
                              title: Text(r),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
    );
  }
}
