import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_qr_page.dart';

class IncomingRequestsPage extends StatefulWidget {
  const IncomingRequestsPage({super.key});
  @override
  State<IncomingRequestsPage> createState() => _IncomingRequestsPageState();
}

class _IncomingRequestsPageState extends State<IncomingRequestsPage> {
  final _api = ReservationApi(
      baseUrl: const String.fromEnvironment('API_BASE_URL',
          defaultValue: 'http://10.0.2.2:5125'));
  late Future<List<Map<String, dynamic>>> _requests;
  bool _busy = false;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  @override
  void initState() {
    super.initState();
    _requests = _api.incoming();
  }

  void _reload() => setState(() => _requests = _api.incoming());

  Future<void> _decide(Map<String, dynamic> item, bool approve) async {
    if (_busy) return;
    setState(() => _busy = true);
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text(
                  approve ? 'Talep onaylansın mı?' : 'Talep reddedilsin mi?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Vazgeç')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Evet'))
              ],
            ));
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _busy = false);
      return;
    }
    final messenger = _messengerKey.currentState!;
    messenger.removeCurrentSnackBar();
    try {
      await _api.decide(item['id'] as String, approve);
      if (!mounted) return;
      _reload();
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Text(approve ? 'Talep onaylandı.' : 'Talep reddedildi.')));
    } catch (error) {
      if (!mounted) return;
      _reload();
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          content: Text(error is ReservationApiException
              ? error.message
              : 'Sunucu yanıtı alınamadı. İşlem durumunu yenilenen listeden kontrol edin.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
      key: _messengerKey,
      child: Scaffold(
        appBar: AppBar(title: const Text('Gelen talepler · Demo'), actions: [
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))
        ]),
        body: FutureBuilder<List<Map<String, dynamic>>>(
            future: _requests,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                    child: TextButton(
                        onPressed: _reload,
                        child: const Text('Yüklenemedi. Tekrar dene')));
              }
              final items = snapshot.data!;
              if (items.isEmpty) {
                return const Center(child: Text('Gelen talep yok.'));
              }
              return ListView(
                  padding: const EdgeInsets.all(16),
                  children: items
                      .map((item) => Card(
                              child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${item['startDate']} – ${item['endDate']}'),
                                  Text('${item['status']}'),
                                  if (item['status'] == 'Approved' ||
                                      item['status'] == 'Active')
                                    OutlinedButton(
                                      onPressed: () async {
                                        final delivery =
                                            item['status'] == 'Approved';
                                        final verified =
                                            await Navigator.of(context)
                                                .push<bool>(
                                          MaterialPageRoute(
                                              builder: (_) => RentalQrPage(
                                                    reservationId:
                                                        item['id'] as String,
                                                    purpose: delivery
                                                        ? 'Delivery'
                                                        : 'Return',
                                                    scanOnly: true,
                                                  )),
                                        );
                                        if (mounted && verified == true) {
                                          _reload();
                                        }
                                      },
                                      child: Text(item['status'] == 'Approved'
                                          ? 'Teslim QR kodunu okut'
                                          : 'İade QR kodunu okut'),
                                    ),
                                  if (item['status'] == 'Pending')
                                    Row(children: [
                                      TextButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(item, false),
                                          child: const Text('Reddet')),
                                      FilledButton(
                                          onPressed: _busy
                                              ? null
                                              : () => _decide(item, true),
                                          child: const Text('Onayla')),
                                    ]),
                                ]),
                          )))
                      .toList());
            }),
      ));
}
