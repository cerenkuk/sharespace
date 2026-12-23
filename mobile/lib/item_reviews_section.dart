import 'package:flutter/material.dart';
import 'item_api.dart';

class ItemReviewsSection extends StatefulWidget {
  const ItemReviewsSection(
      {required this.api, required this.itemId, super.key});
  final ItemApi api;
  final String itemId;
  @override
  State<ItemReviewsSection> createState() => _ItemReviewsSectionState();
}

class _ItemReviewsSectionState extends State<ItemReviewsSection> {
  final List<Map<String, dynamic>> _rows = [];
  int _page = 0;
  int _count = 0;
  num? _average;
  bool _busy = false;
  bool _more = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.api.itemReviews(widget.itemId, page: _page);
      if (!mounted) return;
      setState(() {
        for (final row
            in (data['reviews'] as List).cast<Map<String, dynamic>>()) {
          if (!_rows.any((x) => x['id'] == row['id'])) _rows.add(row);
        }
        _count = data['count'] as int;
        _average = data['averageStars'] as num?;
        _more = data['hasMore'] == true;
        _page++;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Değerlendirmeler şu an yüklenemedi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Değerlendirmeler ve yorumlar',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        if (_count > 0)
          Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.star_rounded, color: Color(0xffc58b28)),
                Text('${_average?.toStringAsFixed(1) ?? "–"} / 5',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('$_count değerlendirme')
              ]),
        if (!_busy && _error == null && _rows.isEmpty)
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Bu ilan için henüz değerlendirme yok. Tamamlanan kiralamaların yorumları burada görünür.'))),
        for (final row in _rows)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            row['authorName'] as String? ??
                                'ShareSpace kullanıcısı',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text('★ ${row['stars']} / 5 · Doğrulanmış kiralama'),
                        if ((row['comment'] as String? ?? '').isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(row['comment'] as String)
                        ],
                      ]))),
        if (_busy)
          const Center(
              child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator())),
        if (_error != null)
          TextButton(onPressed: _load, child: Text('$_error Tekrar dene')),
        if (_more && !_busy && _error == null)
          OutlinedButton(
              onPressed: _load, child: const Text('Diğer yorumları göster')),
      ]);
}
