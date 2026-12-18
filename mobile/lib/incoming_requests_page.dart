import 'rental_evidence_page.dart';
import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_qr_page.dart';
import 'share_ui.dart';

class IncomingRequestsPage extends StatefulWidget {
  const IncomingRequestsPage({this.api, this.verifyQr, super.key});
  final ReservationApi? api;
  final Future<bool?> Function(BuildContext context, String id, String purpose)?
      verifyQr;
  @override
  State<IncomingRequestsPage> createState() => _IncomingRequestsPageState();
}

class _IncomingRequestsPageState extends State<IncomingRequestsPage> {
  late final _api = widget.api ??
      ReservationApi(
          baseUrl: const String.fromEnvironment('API_BASE_URL',
              defaultValue: 'http://10.0.2.2:5125'));
  late Future<List<Map<String, dynamic>>> _requests;
  bool _busy = false;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  String? _scanFeedback;
  bool _scanWarning = false;
  String? _pendingId;
  String? _pendingPurpose;

  bool _confirmed(String purpose, String? status) => purpose == 'Delivery'
      ? status == 'Active' || status == 'Completed'
      : status == 'Completed';

  void _confirmFeedback(String purpose) {
    if (!mounted) return;
    setState(() {
      _pendingId = null;
      _pendingPurpose = null;
      _scanWarning = false;
      _scanFeedback = purpose == 'Delivery'
          ? 'Teslim kaydı doğrulandı.'
          : 'İade kaydı doğrulandı.';
    });
  }

  @override
  void initState() {
    super.initState();
    _requests = _api.incoming();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final next = _api.incoming();
    setState(() {
      _requests = next;
    });
    try {
      final items = await next;
      if (!mounted || _pendingId == null) return;
      for (final item in items) {
        if (item['id'] == _pendingId &&
            _confirmed(_pendingPurpose!, item['status'] as String?)) {
          _confirmFeedback(_pendingPurpose!);
          break;
        }
      }
    } catch (error) {
      debugPrint('Owner list refresh failed (${error.runtimeType})');
      /* Rendered by FutureBuilder; does not undo a confirmed QR operation. */
    }
  }

  Future<void> _scan(Map<String, dynamic> item) async {
    if (_busy) return;
    final purpose = item['status'] == 'Approved' ? 'Delivery' : 'Return';
    var verificationStarted = false;
    setState(() {
      _busy = true;
      _scanFeedback = null;
      _scanWarning = false;
      _pendingId = null;
      _pendingPurpose = null;
    });
    try {
      final current = await _api.getReservation(item['id'] as String);
      if (!mounted) return;
      if (_confirmed(purpose, current['status'] as String?)) {
        await _reload();
        _confirmFeedback(purpose);
        return;
      }
      if (current['status'] !=
          (purpose == 'Delivery' ? 'Approved' : 'Active')) {
        await _reload();
        if (mounted) {
          setState(() => _scanFeedback =
              'Kiralamanın durumu değişmiş. Liste güncellendi.');
        }
        return;
      }
      verificationStarted = true;
      _pendingId = item['id'] as String;
      _pendingPurpose = purpose;
      final verified = widget.verifyQr != null
          ? await widget.verifyQr!(context, item['id'] as String, purpose)
          : await Navigator.of(context).push<bool>(MaterialPageRoute(
              builder: (_) => RentalQrPage(
                  api: _api,
                  reservationId: item['id'] as String,
                  purpose: purpose,
                  scanOnly: true)));
      if (!mounted) return;
      await _reload();
      if (verified == true) {
        _confirmFeedback(purpose);
      }
    } catch (error) {
      debugPrint('Owner QR flow failed (${error.runtimeType})');
      if (!mounted) return;
      try {
        final current = await _api.getReservation(item['id'] as String);
        if (_confirmed(purpose, current['status'] as String?)) {
          await _reload();
          _confirmFeedback(purpose);
          return;
        }
      } catch (probeError) {
        debugPrint(
            'Owner QR reconciliation failed (${probeError.runtimeType})');
      }
      if (!mounted) return;
      setState(() {
        _scanWarning = true;
        _pendingId = verificationStarted ? item['id'] as String : null;
        _pendingPurpose = verificationStarted ? purpose : null;
        _scanFeedback = verificationStarted
            ? 'Doğrulamanın sonucu alınamadı. İşlem tamamlanmış olabilir. Liste yenilendiğinde durum tekrar kontrol edilecek.'
            : 'Kiralamanın güncel durumu alınamadı. Bağlantıyı kontrol edip Yenile düğmesine bas.';
      });
      await _reload();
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
        body: Column(children: [
          if (_scanFeedback != null)
            Padding(
                padding: const EdgeInsets.all(16),
                child:
                    InfoPanel(message: _scanFeedback!, warning: _scanWarning)),
          Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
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
                                              Expanded(
                                                  child: Text(
                                                      item['itemTitle']
                                                              as String? ??
                                                          'Eşya',
                                                      style: TextStyle(
                                                          fontWeight: FontWeight
                                                              .w700))),
                                              StatusBadge(
                                                  item['status'] as String)
                                            ]),
                                            const SizedBox(height: 12),
                                            Text(
                                                '${friendlyDate(item['startDate'])} → ${friendlyDate(item['endDate'])}',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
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
                                                      const EdgeInsets.only(
                                                          top: 16),
                                                  child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        const Text(
                                                            'Kiracının gösterdiği QR kodunu kameranla okut.',
                                                            style: TextStyle(
                                                                color: Colors
                                                                    .black54)),
                                                        const SizedBox(
                                                            height: 10),
                                                        FilledButton.icon(
                                                            onPressed: _busy
                                                                ? null
                                                                : () =>
                                                                    _scan(item),
                                                            icon: const Icon(Icons
                                                                .qr_code_scanner),
                                                            label: Text(item[
                                                                        'status'] ==
                                                                    'Approved'
                                                                ? 'Teslim kodunu okut'
                                                                : 'İade kodunu okut')),
                                                      ])),
                                            TextButton.icon(
                                              icon: const Icon(
                                                  Icons.photo_library_outlined),
                                              label: const Text(
                                                  'Fotoğraflar ve kayıtlar'),
                                              onPressed: () => Navigator
                                                      .of(context)
                                                  .push(MaterialPageRoute(
                                                      builder: (_) =>
                                                          RentalEvidencePage(
                                                              reservationId:
                                                                  item[
                                                                          'id']
                                                                      as String,
                                                              status:
                                                                  item['status']
                                                                      as String,
                                                              api: _api))),
                                            ),
                                            if (item['status'] == 'Pending')
                                              Wrap(spacing: 12, children: [
                                                TextButton(
                                                    onPressed: _busy
                                                        ? null
                                                        : () => _decide(
                                                            item, false),
                                                    child:
                                                        const Text('Reddet')),
                                                FilledButton(
                                                    onPressed: _busy
                                                        ? null
                                                        : () =>
                                                            _decide(item, true),
                                                    child:
                                                        const Text('Onayla')),
                                              ]),
                                          ]),
                                    ))
                                .toList()));
                  })),
        ]),
      ));
}
