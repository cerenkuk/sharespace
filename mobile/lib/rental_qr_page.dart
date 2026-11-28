import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'reservation_api.dart';
import 'share_ui.dart';

class RentalQrPage extends StatefulWidget {
  const RentalQrPage(
      {required this.reservationId,
      required this.purpose,
      this.scanOnly = false,
      super.key});
  final String reservationId;
  final String purpose;
  final bool scanOnly;
  @override
  State<RentalQrPage> createState() => _RentalQrPageState();
}

class _RentalQrPageState extends State<RentalQrPage> {
  final _api = ReservationApi(
      baseUrl: const String.fromEnvironment('API_BASE_URL',
          defaultValue: 'http://10.0.2.2:5125'));
  Map<String, dynamic>? _payload;
  String? _error;
  bool _busy = false;
  DateTime? _expires;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!widget.scanOnly) _issue();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _issue() async {
    setState(() {
      _busy = true;
      _error = null;
      _payload = null;
    });
    try {
      final value = await _api.issueToken(widget.reservationId, widget.purpose);
      if (!mounted) return;
      setState(() {
        _payload = {
          'verificationId': value['verificationId'],
          'reservationId': widget.reservationId,
          'token': value['token'],
          'purpose': widget.purpose == 'Delivery' ? 0 : 1
        };
        _expires = DateTime.now()
            .add(Duration(seconds: value['validForSeconds'] as int));
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = error is ReservationApiException
            ? error.message
            : 'Sunucuya ulaşılamadı. USB bağlantısını kontrol edip tekrar deneyin.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const QrScanPage()));
    if (raw == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var submitted = false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      final value = decoded;
      if (value['purpose'] != (widget.purpose == 'Delivery' ? 0 : 1) ||
          value['reservationId'] != widget.reservationId ||
          value['verificationId'] is! String ||
          value['token'] is! String) {
        throw const FormatException();
      }
      submitted = true;
      await _api.verifyToken(value);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // A response can be lost after the server commits the operation.
      // Reconcile the current rental state before reporting a failure.
      if (submitted) {
        try {
          final reservation = await _api.getReservation(widget.reservationId);
          final expected =
              widget.purpose == 'Delivery' ? 'Active' : 'Completed';
          if (reservation['status'] == expected) {
            if (mounted) Navigator.pop(context, true);
            return;
          }
        } catch (_) {
          /* Keep the original error if the status is unavailable. */
        }
      }
      if (mounted) {
        setState(() => _error = error is FormatException
            ? 'Bu kod seçilen rezervasyona veya işlem türüne ait değil.'
            : error is ReservationApiException
                ? error.message
                : 'Sunucu yanıtı alınamadı. Bağlantıyı kontrol edip listeyi yenileyin.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _expires == null
        ? 0
        : _expires!.difference(DateTime.now()).inSeconds.clamp(0, 300);
    final delivery = widget.purpose == 'Delivery';
    final title = delivery ? 'Teslim' : 'İade';
    return Scaffold(
        appBar: AppBar(
            title:
                Text(widget.scanOnly ? '$title kodunu okut' : '$title kodum')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(
                        avatar: Icon(
                            widget.scanOnly
                                ? Icons.qr_code_scanner
                                : Icons.qr_code_2,
                            size: 18),
                        label: Text(widget.scanOnly
                            ? 'Eşya sahibi · Kod okutma'
                            : 'Kiracı · Kod gösterme'))),
                const SizedBox(height: 14),
                Text(
                    widget.scanOnly
                        ? 'Kiracının kodunu okut'
                        : 'Bu kodu eşya sahibine göster',
                    style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: shareInk)),
                const SizedBox(height: 10),
                Text(
                    widget.scanOnly
                        ? 'Aşağıdaki düğmeyle kamerayı aç. Kiracının ekranındaki güncel $title kodunu okut.'
                        : 'Eşya sahibi kendi ekranındaki “$title kodunu okut” düğmesini kullanacak.',
                    style: const TextStyle(height: 1.5, color: Colors.black54)),
                const SizedBox(height: 14),
                Text('Kiralama #${widget.reservationId.substring(0, 8)}',
                    style:
                        const TextStyle(color: Colors.black54, fontSize: 12)),
                if (_payload != null && seconds > 0) ...[
                  const SizedBox(height: 20),
                  Center(
                      child: Container(
                          padding: const EdgeInsets.all(10),
                          color: Colors.white,
                          child: LayoutBuilder(
                              builder: (context, constraints) => QrImageView(
                                  data: jsonEncode(_payload),
                                  size:
                                      constraints.maxWidth.clamp(100.0, 260.0),
                                  backgroundColor: Colors.white)))),
                  const SizedBox(height: 14),
                  Center(
                      child: Chip(
                          avatar: const Icon(Icons.timer_outlined, size: 18),
                          label: Text(
                              'Geçerlilik: ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'))),
                ],
                if (_payload != null && seconds == 0)
                  const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: InfoPanel(
                          warning: true,
                          title: 'Kodun süresi doldu',
                          message:
                              'Yeni bir kod oluşturup eşya sahibine göster.')),
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: InfoPanel(
                          warning: true,
                          title: 'İşlem tamamlanamadı',
                          message: _error!)),
                if (_busy) const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 16),
                if (!widget.scanOnly)
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _issue,
                      icon: const Icon(Icons.refresh),
                      label: Text(_payload == null
                          ? 'QR kodunu oluştur'
                          : 'Kodu yenile')),
                if (widget.scanOnly)
                  FilledButton.icon(
                      onPressed: _busy ? null : _scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Kamerayı aç ve okut')),
              ])),
          InfoPanel(
              title: delivery ? 'Okutulduktan sonra' : 'İade tamamlandığında',
              message: delivery
                  ? 'Teslim kaydedilir ve kiralama başlar. Kod tek kullanımlıktır.'
                  : 'Kiralama tamamlanır. Önce iade fotoğrafının kaydedildiğinden emin ol.'),
          const SizedBox(height: 12),
          const Text(
              'Kod yalnızca bu kiralama için geçerlidir. Kod gösterme ve fotoğraf karşılaştırma ayrı işlemlerdir.',
              style:
                  TextStyle(fontSize: 12, color: Colors.black54, height: 1.5)),
        ]));
  }
}

class QrScanPage extends StatefulWidget {
  const QrScanPage({super.key});
  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('QR okut')),
      body: Stack(children: [
        MobileScanner(onDetect: (capture) {
          if (_done) return;
          for (final barcode in capture.barcodes) {
            if (barcode.rawValue != null) {
              _done = true;
              Navigator.pop(context, barcode.rawValue);
              break;
            }
          }
        }),
        const Positioned(
            left: 20,
            right: 20,
            bottom: 30,
            child: Card(
                child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                        'Karşı tarafın ekranındaki güncel QR kodunu kameraya tut. Okunduğunda bu ekran kapanır.',
                        textAlign: TextAlign.center)))),
      ]));
}
