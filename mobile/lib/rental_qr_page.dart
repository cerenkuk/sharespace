import 'dart:async';
import 'dart:convert';
import 'dart:io';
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
      this.api,
      this.scanCode,
      super.key});
  final String reservationId;
  final String purpose;
  final bool scanOnly;
  final ReservationApi? api;
  final Future<String?> Function()? scanCode;
  @override
  State<RentalQrPage> createState() => _RentalQrPageState();
}

class _RentalQrPageState extends State<RentalQrPage>
    with WidgetsBindingObserver {
  late final _api = widget.api ??
      ReservationApi(
          baseUrl: const String.fromEnvironment('API_BASE_URL',
              defaultValue: 'http://10.0.2.2:5125'));
  Map<String, dynamic>? _payload;
  String? _error;
  bool _busy = false;
  DateTime? _expires;
  Timer? _timer;
  bool _checking = false;
  bool _finished = false;
  bool _appActive = true;
  String? _statusNote;
  bool _verificationUncertain = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.scanOnly) _issue();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (_appActive && (_payload != null || _verificationUncertain)) {
      unawaited(_checkState(silent: true));
    }
  }

  String _failureMessage(Object error, {bool invalidCode = false}) {
    if (error is ReservationApiException) return error.message;
    if (error is SocketException || error is HttpException) {
      return 'Sunucuya bağlantı kurulamadı. Telefonun bilgisayar bağlantısını ve sunucunun açık olduğunu kontrol edip tekrar dene.';
    }
    if (error is TimeoutException) {
      return 'Sunucu yanıtı gecikti. İşlemin durumunu kontrol et; tamamlanmamışsa tekrar dene.';
    }
    if (error is FormatException) {
      return invalidCode
          ? 'Bu kod seçilen rezervasyona veya işlem türüne ait değil.'
          : 'Sunucudan gelen QR bilgileri okunamadı. Listeyi yenileyip tekrar dene.';
    }
    return 'QR işlemi tamamlanamadı. Tekrar dene.';
  }

  Future<bool> _finishIfCompleted() async {
    if (_finished) return true;
    final reservation = await _api.getReservation(widget.reservationId);
    final status = reservation['status'];
    final completed = widget.purpose == 'Delivery'
        ? status == 'Active' || status == 'Completed'
        : status == 'Completed';
    if (!completed || !mounted) return false;
    _finished = true;
    _timer?.cancel();
    Navigator.pop(context, true);
    return true;
  }

  Future<void> _checkState({bool silent = false}) async {
    if (!mounted || _checking || _busy || _finished) return;
    _checking = true;
    if (!silent) {
      setState(() {
        _error = null;
        _statusNote = null;
      });
    }
    try {
      if (await _finishIfCompleted()) return;
      if (_verificationUncertain && mounted) {
        _timer?.cancel();
        setState(() {
          _verificationUncertain = false;
          _error = null;
          _statusNote =
              'Sunucuda henüz doğrulanmış kayıt görünmüyor. Güncel kodu tekrar okutabilirsin.';
        });
      } else if (!silent && mounted) {
        setState(() => _statusNote =
            'Kod henüz doğrulanmadı. Eşya sahibi okuttuğunda bu ekran otomatik kapanır.');
      }
    } catch (error) {
      // Never log QR contents, tokens or response bodies.
      debugPrint('QR status check failed (${error.runtimeType})');
      if (!silent && mounted) setState(() => _error = _failureMessage(error));
    } finally {
      _checking = false;
      if (!silent && mounted && !_finished) setState(() {});
    }
  }

  void _watchUncertainVerification() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted || _finished || !_verificationUncertain) {
        timer.cancel();
        return;
      }
      if (_appActive) unawaited(_checkState(silent: true));
      if (timer.tick >= 10) timer.cancel();
    });
  }

  Future<void> _issue() async {
    _timer?.cancel();
    setState(() {
      _busy = true;
      _error = null;
      _payload = null;
      _expires = null;
      _statusNote = null;
    });
    try {
      final value = await _api.issueToken(widget.reservationId, widget.purpose);
      if (!mounted || _finished) return;
      final id = value['verificationId'];
      final token = value['token'];
      final ttl = value['validForSeconds'];
      if (id is! String ||
          id.isEmpty ||
          token is! String ||
          !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(token) ||
          value['purpose'] != widget.purpose ||
          ttl is! num ||
          !ttl.isFinite ||
          ttl <= 0 ||
          ttl > 300 ||
          ttl % 1 != 0) {
        throw const FormatException('Invalid QR response');
      }
      setState(() {
        _payload = {
          'verificationId': value['verificationId'],
          'reservationId': widget.reservationId,
          'token': value['token'],
          'purpose': widget.purpose == 'Delivery' ? 0 : 1
        };
        _expires = DateTime.now().add(Duration(seconds: ttl.toInt()));
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _finished) return;
        setState(() {});
        final expired = !DateTime.now().isBefore(_expires!);
        if (_appActive && (expired || timer.tick % 3 == 0)) {
          unawaited(_checkState(silent: true));
        }
        if (expired) timer.cancel();
      });
    } catch (error) {
      if (error is ReservationApiException && error.statusCode == 409) {
        try {
          if (await _finishIfCompleted()) return;
        } catch (_) {
          /* Preserve the original error when state is unavailable. */
        }
      }
      debugPrint('QR issue failed (${error.runtimeType})');
      if (mounted) {
        setState(() => _error = _failureMessage(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    if (_busy || _finished || _verificationUncertain) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var submitted = false;
    try {
      final raw = widget.scanCode != null
          ? await widget.scanCode!()
          : await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => const QrScanPage()));
      if (raw == null || !mounted) return;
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
      if (mounted) {
        _finished = true;
        Navigator.pop(context, true);
      }
    } catch (error) {
      // A response can be lost after the server commits the operation.
      // Reconcile the current rental state before reporting a failure.
      if (submitted) {
        try {
          if (await _finishIfCompleted()) return;
        } catch (_) {
          /* Keep the original error if the status is unavailable. */
        }
      }
      if (mounted) {
        debugPrint('QR verification failed (${error.runtimeType})');
        final rejected = error is ReservationApiException &&
            error.statusCode != null &&
            error.statusCode! >= 400 &&
            error.statusCode! < 500;
        setState(() {
          _verificationUncertain = submitted && !rejected;
          _error = _verificationUncertain
              ? 'Doğrulama isteği gönderildi ama sonucu henüz alınamadı. İşlem tamamlanmış olabilir. Durumu kontrol et; kodu hemen tekrar okutma.'
              : _failureMessage(error,
                  invalidCode: error is FormatException && !submitted);
        });
        if (_verificationUncertain) _watchUncertainVerification();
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
                          title: _verificationUncertain
                              ? 'Sonuç henüz doğrulanamadı'
                              : 'İşlem tamamlanamadı',
                          message: _error!)),
                if (_statusNote != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: InfoPanel(message: _statusNote!)),
                if (_busy) const Center(child: CircularProgressIndicator()),
                const SizedBox(height: 16),
                if (!widget.scanOnly)
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _issue,
                      icon: const Icon(Icons.refresh),
                      label: Text(_payload == null
                          ? 'QR kodunu oluştur'
                          : 'Kodu yenile')),
                TextButton.icon(
                    onPressed: _busy || _checking ? null : () => _checkState(),
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text('$title durumunu kontrol et')),
                if (widget.scanOnly)
                  FilledButton.icon(
                      onPressed: _busy || _verificationUncertain ? null : _scan,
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
