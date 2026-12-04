import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_qr_page.dart';
import 'share_ui.dart';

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

  Future<void> _reload() async {
    final next = _api.incoming();
    setState(() => _requests = next);
    try {
      await next;
    } catch (_) {/* Rendered by FutureBuilder. */}
  }

  Future<void> _scan(Map<String, dynamic> item) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final current = await _api.getReservation(item['id'] as String);
      if (!mounted) return;
      if (!['Approved', 'Active'].contains(current['status'])) {
        await _reload();
        return;
      }
      final delivery = current['status'] == 'Approved';
      final verified = await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => RentalQrPage(
              api: _api,
              reservationId: item['id'] as String,
              purpose: delivery ? 'Delivery' : 'Return',
              scanOnly: true)));
      if (!mounted) return;
      await _reload();
      if (verified == true) {
        _messengerKey.currentState?.showSnackBar(SnackBar(
            content: Text(delivery
                ? 'Teslim kaydı doğrulandı. Kiralama sürüyor.'
                : 'İade kaydı doğrulandı. Kiralama tamamlandı.')));
      }
    } catch (_) {
      _messengerKey.currentState?.showSnackBar(const SnackBar(
          content: Text('Bağlantı kurulamadı. Tekrar deneyin.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
        appBar: AppBar(title: const Text('Gelen talepler'), actions: [
          IconButton(
              onPressed: _busy ? null : _reload,
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh))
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
              return RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: items
                          .map((item) => SectionCard(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        const Expanded(
                                            child: Text('Deneme eşyası',
                                                style: TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700))),
                                        StatusBadge(item['status'] as String)
                                      ]),
                                      const SizedBox(height: 12),
                                      Text(
                                          '${friendlyDate(item['startDate'])} → ${friendlyDate(item['endDate'])}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600)),
                                      const SizedBox(height: 8),
                                      Text(
                                          'Kiralama #${(item['id'] as String).substring(0, 8)}',
                                          style: const TextStyle(
                                              color: Colors.black54,
                                              fontSize: 12)),
                                      if (item['status'] == 'Approved' ||
                                          item['status'] == 'Active')
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 16),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  const Text(
                                                      'Kiracının gösterdiği QR kodunu kameranla okut.',
                                                      style: TextStyle(
                                                          color:
                                                              Colors.black54)),
                                                  const SizedBox(height: 10),
                                                  FilledButton.icon(
                                                      onPressed: _busy
                                                          ? null
                                                          : () => _scan(item),
                                                      icon: const Icon(Icons
                                                          .qr_code_scanner),
                                                      label: Text(item[
                                                                  'status'] ==
                                                              'Approved'
                                                          ? 'Teslim kodunu okut'
                                                          : 'İade kodunu okut')),
                                                ])),
                                      if (item['status'] == 'Pending')
                                        Wrap(spacing: 12, children: [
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
                              ))
                          .toList()));
            }),
      ));
}
