import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_evidence_page.dart';
import 'share_ui.dart';
import 'services/api_client.dart';
import 'test_payment_page.dart';

class ReservationListPage extends StatefulWidget {
  const ReservationListPage({this.api, this.session, super.key});
  final ReservationApi? api;
  final ApiClient? session;

  @override
  State<ReservationListPage> createState() => _ReservationListPageState();
}

class _ReservationListPageState extends State<ReservationListPage> {
  late final _api = widget.api ??
      ReservationApi(
          baseUrl: const String.fromEnvironment('API_BASE_URL',
              defaultValue: 'http://10.0.2.2:5125'));
  late Future<List<Map<String, dynamic>>> _items;
  bool _activeOnly = false;
  bool _pastOnly = false;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<List<Map<String, dynamic>>> _load() => _api.list();

  Future<void> _refresh() async {
    if (!mounted) return;
    final next = _load();
    setState(() {
      _items = next;
    });
    try {
      await next;
    } catch (_) {/* FutureBuilder displays the error. */}
  }

  String _status(String status) => rentalStatusLabel(status);

  Future<void> _payment(Map<String, dynamic> item) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => TestPaymentPage(
            reservationId: item['id'] as String,
            session:
                widget.session ?? ApiClient(baseUrl: '${_api.baseUrl}/api'))));
    if (mounted) await _refresh();
  }

  Future<void> _detail(Map<String, dynamic> item) async {
    try {
      item = await _api.getReservation(item['id'] as String);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Güncel durum alınamadı. Tekrar deneyin.')));
      }
      return;
    }
    if (!mounted) return;
    final cancellable = item['isRenter'] != false &&
        (item['status'] == 'Pending' || item['status'] == 'Approved');
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Rezervasyon detayı'),
              content: Text(
                  'Tarih: ${friendlyDate(item['startDate'])} – ${friendlyDate(item['endDate'])}\n'
                  'Durum: ${_status(item['status'] as String)}\n'
                  '${item['totalPrice'] is num ? 'Kiralama bedeli: ${(item['totalPrice'] as num).toStringAsFixed(2)} ₺\n' : ''}'
                  '${item['agreedDepositAmount'] is num ? 'Depozito: ${(item['agreedDepositAmount'] as num).toStringAsFixed(2)} ₺\n' : ''}'
                  '\nRezervasyon no: ${item['id']}'),
              actions: [
                TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context, false);
                      _payment(item);
                    },
                    icon: const Icon(Icons.credit_card_outlined),
                    label: const Text('Test ödemeyi aç')),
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
        appBar: AppBar(title: const Text('Kiralamalarım'), actions: [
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
              final items = snapshot.data!
                  .where((item) =>
                      !_activeOnly ||
                      ['Pending', 'Approved', 'Active']
                          .contains(item['status']))
                  .where((item) =>
                      !_pastOnly ||
                      ['Completed', 'Cancelled', 'Rejected']
                          .contains(item['status']))
                  .toList();
              return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text('Kiralama yolculuğun',
                          style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: shareInk)),
                      const SizedBox(height: 6),
                      const Text(
                          'Onay → Test ödeme → Teslim QR → Kullanım → İade QR'),
                      const SizedBox(height: 6),
                      const Text(
                          'Test ödeme gerçek para çekmez. Önce ilan sahibinin onayını bekle.'),
                      const SizedBox(height: 16),
                      Wrap(spacing: 8, children: [
                        ChoiceChip(
                            label: const Text('Tümü'),
                            selected: !_activeOnly && !_pastOnly,
                            onSelected: (_) {
                              setState(() {
                                _activeOnly = false;
                                _pastOnly = false;
                              });
                              _refresh();
                            }),
                        ChoiceChip(
                            label: const Text('Devam edenler'),
                            selected: _activeOnly,
                            onSelected: (_) {
                              setState(() {
                                _activeOnly = true;
                                _pastOnly = false;
                              });
                            }),
                        ChoiceChip(
                            label: const Text('Geçmiş'),
                            selected: _pastOnly,
                            onSelected: (_) {
                              setState(() {
                                _activeOnly = false;
                                _pastOnly = true;
                              });
                            }),
                      ]),
                      const SizedBox(height: 16),
                      ...(items.isEmpty
                          ? [
                              const Padding(
                                  padding: EdgeInsets.all(24),
                                  child:
                                      Text('Bu görünümde kiralama bulunmuyor.'))
                            ]
                          : items
                              .map((item) => SectionCard(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                        RentalHeading(
                                            title:
                                                item['itemTitle'] as String? ??
                                                    'Eşya',
                                            status: item['status'] as String,
                                            icon: Icons.inventory_2_outlined),
                                        const SizedBox(height: 8),
                                        Text(
                                            item['isRenter'] == false
                                                ? 'İlan sahibi olarak'
                                                : 'Kiracı olarak',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall),
                                        const SizedBox(height: 14),
                                        Text(
                                            '${friendlyDate(item['startDate'])} → ${friendlyDate(item['endDate'])}',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600)),
                                        const SizedBox(height: 12),
                                        FilledButton.icon(
                                            key: ValueKey(
                                                'rental-payment-${item['id']}'),
                                            onPressed: () => _payment(item),
                                            icon: const Icon(
                                                Icons.credit_card_outlined),
                                            label: Text(item['isRenter'] ==
                                                    false
                                                ? 'Test ödeme kayıtları'
                                                : item['status'] == 'Approved'
                                                    ? 'Test ödemeyi aç'
                                                    : 'Test ödeme ve işlem geçmişi')),
                                        if (item['status'] == 'Pending')
                                          const Padding(
                                              padding: EdgeInsets.only(top: 8),
                                              child: Text(
                                                  'Ödeme, ilan sahibi talebi onayladığında açılır.')),
                                        if (['Approved', 'Active', 'Completed']
                                            .contains(item['status'])) ...[
                                          const SizedBox(height: 18),
                                          RentalProgress(
                                              item['status'] as String),
                                          const SizedBox(height: 18),
                                          FilledButton.icon(
                                              icon: const Icon(
                                                  Icons.photo_library_outlined),
                                              onPressed: () async {
                                                await Navigator.of(context).push<
                                                        void>(
                                                    MaterialPageRoute(
                                                        builder: (_) =>
                                                            RentalEvidencePage(
                                                                api: _api,
                                                                reservationId:
                                                                    item['id']
                                                                        as String,
                                                                status: item[
                                                                        'status']
                                                                    as String)));
                                                if (mounted) await _refresh();
                                              },
                                              label: Text(item['status'] ==
                                                      'Completed'
                                                  ? 'Fotoğraflar ve kayıtlar'
                                                  : 'Teslim / iade adımlarını aç')),
                                        ],
                                        TextButton(
                                            onPressed: () => _detail(item),
                                            child: const Text(
                                                'Rezervasyon detayı')),
                                      ])))
                              .toList()),
                    ],
                  ));
            }),
      );
}
