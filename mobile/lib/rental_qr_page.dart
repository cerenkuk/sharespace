import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'reservation_api.dart';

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
      final value = jsonDecode(raw) as Map<String, dynamic>;
      if (value['purpose'] != (widget.purpose == 'Delivery' ? 0 : 1) ||
          value['reservationId'] != widget.reservationId) {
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
    return Scaffold(
        appBar: AppBar(
            title: Text(widget.purpose == 'Delivery'
                ? 'Teslim doğrulaması · Demo'
                : 'İade doğrulaması · Demo')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          if (widget.purpose == 'Return')
            const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                    'İade fotoğrafını önce kaydedin. İade QR kodu doğrulanınca kiralama tamamlanır.')),
          const Text(
              'Bu kod yalnızca bu işlem içindir. 5 dakika geçerlidir ve bir kez kullanılabilir.'),
          if (_payload != null && seconds > 0)
            Center(
                child: QrImageView(
                    data: jsonEncode(_payload),
                    size: 240,
                    backgroundColor: Colors.white)),
          if (_payload != null) Text('Kalan süre: $seconds saniye'),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          if (_busy) const Center(child: CircularProgressIndicator()),
          if (!widget.scanOnly)
            FilledButton(
                onPressed: _busy ? null : _issue,
                child: const Text('Yeni kod oluştur')),
          if (widget.scanOnly)
            OutlinedButton(
                onPressed: _busy ? null : _scan,
                child: const Text('Kamerayla kod okut')),
          const SizedBox(height: 16),
          if (!widget.scanOnly) const Text('Kodu eşya sahibine gösterin.'),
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
      appBar: AppBar(title: const Text('QR kodu okut')),
      body: MobileScanner(onDetect: (capture) {
        if (_done) return;
        for (final barcode in capture.barcodes) {
          if (barcode.rawValue != null) {
            _done = true;
            Navigator.pop(context, barcode.rawValue);
            break;
          }
        }
      }));
}
