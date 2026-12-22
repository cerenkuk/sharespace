import 'package:flutter/material.dart';
import 'community_api.dart';
import 'community_pages.dart';
import '../test_payment_page.dart' show testPaymentStatus;

class AdminTestPaymentsPage extends StatefulWidget {
  const AdminTestPaymentsPage({required this.api, super.key});
  final CommunityApi api;
  @override
  State<AdminTestPaymentsPage> createState() => _AdminTestPaymentsPageState();
}

class _AdminTestPaymentsPageState extends State<AdminTestPaymentsPage> {
  int _page = 0;
  String? _status;
  DateTimeRange? _range;
  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  Future<void> _pick(VoidCallback refresh) async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(now.year + 1),
        initialDateRange: _range);
    if (!mounted || selected == null) return;
    setState(() {
      _range = selected;
      _page = 0;
    });
    refresh();
  }

  String _money(dynamic value) =>
      '${(value as num? ?? 0).toStringAsFixed(2)} ₺';
  @override
  Widget build(BuildContext context) => CommunityDataPage<Map<String, dynamic>>(
      title: 'Test ödeme kayıtları',
      load: () =>
          widget.api.object('admin/test-payments?${Uri(queryParameters: {
                'page': '$_page',
                if (_status != null) 'status': _status,
                if (_range != null) 'from': _date(_range!.start),
                if (_range != null) 'to': _date(_range!.end),
              }).query}'),
      content: (context, data, refresh) => [
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'TEST KAYITLARI · Bu tutarlar gerçek tahsilat veya gelir değildir. Tarih filtresi UTC işlem tarihine göre uygulanır.'))),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: () => _pick(refresh),
                  icon: const Icon(Icons.date_range),
                  label: Text(_range == null
                      ? 'Tarih seç'
                      : '${_date(_range!.start)} – ${_date(_range!.end)}')),
              TextButton(
                  onPressed: () {
                    setState(() {
                      _range = null;
                      _page = 0;
                    });
                    refresh();
                  },
                  child: const Text('Tarihleri temizle')),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final entry in <String?, String>{
                null: 'Tümü',
                'Succeeded': 'Başarılı',
                'Failed': 'Başarısız',
                'Refunded': 'İade'
              }.entries)
                ChoiceChip(
                    label: Text(entry.value),
                    selected: _status == entry.key,
                    onSelected: (_) {
                      setState(() {
                        _status = entry.key;
                        _page = 0;
                      });
                      refresh();
                    }),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in {
                'Test işlem': '${data['totalCount']}',
                'Başarılı': '${data['successfulCount']}',
                'Başarısız': '${data['failedCount']}',
                'İade': '${data['refundedCount']}',
                'Test ödeme toplamı': _money(data['testPaidAmount']),
                'Test iade toplamı': _money(data['testRefundedAmount']),
              }.entries)
                SizedBox(
                    width: 180,
                    child: Card(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(e.key),
                                  const SizedBox(height: 8),
                                  Text(e.value,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                ])))),
            ]),
            if ((data['payments'] as List).isEmpty)
              const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Bu filtrelerde test ödeme kaydı yok.')),
            for (final item
                in (data['payments'] as List).cast<Map<String, dynamic>>())
              Builder(builder: (context) {
                final p = item['payment'] as Map<String, dynamic>;
                return Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.science_outlined),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: Text(item['title'] as String,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium)),
                                  ]),
                              const SizedBox(height: 12),
                              Text(testPaymentStatus(p['status'] as String)),
                              Text('Test tutarı: ${_money(p['totalAmount'])}'),
                              Text(communityDate(context, p['createdAtUtc'])),
                              SelectableText(
                                  'İşlem: ${p['id']}\nKiralama: ${p['reservationId']}',
                                  style: Theme.of(context).textTheme.bodySmall),
                              if (p['status'] == 'Succeeded')
                                TextButton.icon(
                                    icon: const Icon(Icons.undo),
                                    label: const Text('Test iadesi oluştur'),
                                    onPressed: () async {
                                      final confirmed = await showDialog<bool>(
                                          context: context,
                                          builder: (dialog) => AlertDialog(
                                                  title: const Text(
                                                      'Tam test iadesi oluşturulsun mu?'),
                                                  content: const Text(
                                                      'Bu işlem yalnızca test kaydını iade durumuna geçirir; gerçek para hareketi yoktur.'),
                                                  actions: [
                                                    TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                dialog, false),
                                                        child: const Text(
                                                            'Vazgeç')),
                                                    FilledButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                dialog, true),
                                                        child: const Text(
                                                            'Test iadesi'))
                                                  ]));
                                      if (confirmed != true ||
                                          !context.mounted) {
                                        return;
                                      }
                                      await communityAction(context, () async {
                                        await widget.api.request(
                                            'admin/test-payments/${p['id']}/refund',
                                            method: 'PUT');
                                        refresh();
                                      });
                                    }),
                            ])));
              }),
            Row(children: [
              if (_page > 0)
                TextButton(
                    onPressed: () {
                      setState(() => _page--);
                      refresh();
                    },
                    child: const Text('Önceki')),
              if (data['hasMore'] == true)
                TextButton(
                    onPressed: () {
                      setState(() => _page++);
                      refresh();
                    },
                    child: const Text('Sonraki')),
            ]),
          ]);
}
