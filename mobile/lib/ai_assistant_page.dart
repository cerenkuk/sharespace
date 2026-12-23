import 'package:flutter/material.dart';
import 'item_api.dart';
import 'item_detail_page.dart';

class AiAssistantPage extends StatefulWidget {
  const AiAssistantPage({this.api, super.key});
  final ItemApi? api;

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  late final ItemApi _api = widget.api ?? ItemApi();
  final TextEditingController _promptCtrl = TextEditingController();

  bool _loading = false;
  AiSearchResultModel? _result;
  String? _error;

  final List<String> _samplePrompts = const [
    'Bu hafta sonu kamp için günlük 350 TL altı çadır arıyorum',
    'Evde tadilat için 2 günlük şarjlı matkap lazım',
    'Sunum ve film gecesi için projeksiyon cihazı arıyorum',
    'Doğa çekimi için kamera veya tripod lazım',
  ];

  Future<void> _runAiSearch([String? preset]) async {
    final query = (preset ?? _promptCtrl.text).trim();
    if (query.isEmpty) return;
    if (preset != null) _promptCtrl.text = preset;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await _api.aiSearch(query);
      if (!mounted) return;
      setState(() {
        _result = res;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error =
            'AI asistan şu an yanıt veremedi. Sunucu bağlantısını kontrol edin.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI İhtiyaç Asistanı')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.auto_awesome,
                          color:
                              Theme.of(context).colorScheme.onPrimaryContainer),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(
                        'İhtiyacını Doğal Dille Anlat',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onPrimaryContainer,
                                ),
                      )),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ne yapmak istediğini, bütçeni ve süreyi yaz; yapay zekâ en uygun ve müsait eşyaları gerekçesiyle önersin.',
                    style: TextStyle(
                        color:
                            Theme.of(context).colorScheme.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _promptCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              hintText:
                  'Örn: Hafta sonu Erzurum\'da kamp için 300 TL altı çadır lazım...',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _loading ? null : () => _runAiSearch(),
            icon: _loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.psychology),
            label: const Text('Uygun Eşyaları Bul'),
          ),
          const SizedBox(height: 16),
          Text('Örnek İhtiyaçlar',
              style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _samplePrompts
                .map(
                  (p) => ActionChip(
                    label: Text(p, style: const TextStyle(fontSize: 12)),
                    onPressed: _loading ? null : () => _runAiSearch(p),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_result != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_outline),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_result!.summaryExplanation)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_result!.recommendedItems.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Bu kriterlere uyan aktif ilan bulunamadı.',
                    textAlign: TextAlign.center),
              ),
            ..._result!.recommendedItems.map(
              (item) => Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  title: Text(item.title,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                          '${item.categoryName} · ${item.city}/${item.district}'),
                      if (item.aiExplanation != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.aiExplanation!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                  trailing: Text(
                    '${item.dailyPrice.toStringAsFixed(0)} ₺/gün',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ItemDetailPage(itemId: item.id, api: _api),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
