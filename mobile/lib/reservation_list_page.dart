import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_qr_page.dart';
import 'rental_evidence_page.dart';

class ReservationListPage extends StatefulWidget {
  const ReservationListPage({super.key});

  @override
  State<ReservationListPage> createState() => _ReservationListPageState();
}

class _ReservationListPageState extends State<ReservationListPage> {
  final _api = ReservationApi(
      baseUrl: const String.fromEnvironment('API_BASE_URL',
          defaultValue: 'http://10.0.2.2:5125'));
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<List<Map<String, dynamic>>> _load() =>
      _api.list(const String.fromEnvironment('DEMO_RENTER_ID',
          defaultValue: '00000000-0000-0000-0000-000000000002'));

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _items = next);
    try {
      await next;
    } catch (_) {/* FutureBuilder displays the error. */}
  }

  String _status(String status) =>
      const {
        'Pending': 'Onay bekliyor',
        'Approved': 'Onaylandı',
        'Cancelled': 'İptal edildi',
        'Rejected': 'Reddedildi',
        'Active': 'Kiralama sürüyor',
        'Completed': 'Tamamlandı',
      }[status] ??
      status;

  Future<void> _detail(Map<String, dynamic> item) async {
    if (item['status'] == 'Approved' ||
        item['status'] == 'Active' ||
        item['status'] == 'Completed') {
      final choice = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
                title: const Text('Kiralama işlemleri'),
                children: [
                  if (item['status'] != 'Completed')
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, 'qr'),
                        child: Text(item['status'] == 'Approved'
                            ? 'Teslim QR kodu'
                            : 'İade QR kodu')),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'evidence'),
                      child: const Text('Fotoğraflar / hasar / karşılaştırma')),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, 'detail'),
                      child: const Text('Detay / iptal')),
                ],
              ));
      if (!mounted || choice == null) return;
      if (choice == 'evidence') {
        await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => RentalEvidencePage(
                reservationId: item['id'] as String,
                status: item['status'] as String)));
        return;
      }
      if (choice == 'qr') {
        await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => RentalQrPage(
                reservationId: item['id'] as String,
                purpose:
                    item['status'] == 'Approved' ? 'Delivery' : 'Return')));
        if (mounted) await _refresh();
        return;
      }
    }
    final cancellable =
        item['status'] == 'Pending' || item['status'] == 'Approved';
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Rezervasyon detayı'),
              content: Text('Tarih: ${item['startDate']} – ${item['endDate']}\n'
                  'Durum: ${_status(item['status'] as String)}\n\nRezervasyon no: ${item['id']}'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Kapat')),
                if (cancellable)
                  TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('İptal et')),
              ],
            ));
    if (confirmed != true || !mounted) return;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Rezervasyon iptal edilsin mi?'),
              content:
                  const Text('Bu tarihler yeniden kiralanabilir hâle gelecek.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Vazgeç')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('İptal et')),
              ],
            ));
    if (accepted != true || !mounted) return;
    try {
      await _api.cancel(item['id'] as String);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rezervasyon iptal edildi.')));
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(error is ReservationApiException
              ? error.message
              : 'Sunucuya ulaşılamadı. Tekrar deneyin.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Rezervasyonlarım'), actions: [
          IconButton(
              onPressed: _refresh,
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh)),
        ]),
        body: FutureBuilder<List<Map<String, dynamic>>>(
            future: _items,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Rezervasyonlar yüklenemedi.'),
                  TextButton(
                      onPressed: _refresh, child: const Text('Tekrar dene')),
                ]));
              }
              final items = snapshot.data!;
              return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: items.isEmpty
                        ? [
                            const Padding(
                                padding: EdgeInsets.all(24),
                                child: Text('Henüz rezervasyon talebiniz yok.'))
                          ]
                        : items
                            .map((item) => Card(
                                    child: ListTile(
                                  leading: const Icon(Icons.event_note),
                                  title: Text(
                                      '${item['startDate']} – ${item['endDate']}'),
                                  subtitle:
                                      Text(_status(item['status'] as String)),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: () => _detail(item),
                                )))
                            .toList(),
                  ));
            }),
      );
}
