import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'services/api_client.dart';
import 'community/community_pages.dart' show communityDate;

String testPaymentStatus(String status) => switch (status) {
      'Succeeded' => 'Test ödeme başarılı',
      'Refunded' => 'Test iade tamamlandı',
      _ => 'Test ödeme reddedildi',
    };

class TestPaymentApi {
  TestPaymentApi({required this.session, http.Client? client})
      : _client = client ?? http.Client();
  final ApiClient session;
  final http.Client _client;
  void close() => _client.close();
  Future<dynamic> request(String path,
      {String method = 'GET', Map<String, dynamic>? data}) async {
    final request = http.Request(method, Uri.parse('${session.baseUrl}/$path'));
    request.headers.addAll(await session.authorizationHeaders());
    if (data != null) request.body = jsonEncode(data);
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 90));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body.isEmpty ? null : jsonDecode(response.body);
    }
    String? message;
    try {
      message = (jsonDecode(response.body) as Map)['message'] as String?;
    } catch (_) {}
    throw Exception(
        message ?? 'İşlem tamamlanamadı. Bağlantını ve oturumunu kontrol et.');
  }
}

/// Only public simulator fixtures are accepted. No card data goes into API calls.
String? testCardScenario(String card, String expiry, String cvv) {
  if (expiry.trim() != '12/30' || cvv.trim() != '123') return null;
  return switch (card.replaceAll(' ', '')) {
    '4242424242424242' => 'success',
    '4000000000000002' => 'decline',
    _ => null,
  };
}

String _attemptId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final h = bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class TestPaymentPage extends StatefulWidget {
  const TestPaymentPage(
      {required this.reservationId,
      required this.session,
      this.api,
      super.key});
  final String reservationId;
  final ApiClient session;
  final TestPaymentApi? api;
  @override
  State<TestPaymentPage> createState() => _TestPaymentPageState();
}

class _TestPaymentPageState extends State<TestPaymentPage> {
  late final _api = widget.api ?? TestPaymentApi(session: widget.session);
  late Future<Map<String, dynamic>> _data = _load();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _holder = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _attempt;
  String? _scenario;
  Map<String, dynamic>? _result;
  String get _path => 'reservations/${widget.reservationId}/test-payments';
  Future<Map<String, dynamic>> _load() async =>
      await _api.request(_path) as Map<String, dynamic>;
  void _refresh() => setState(() {
        _data = _load();
      });

  void _fill(bool declined) {
    setState(() {
      _number.text = declined ? '4000 0000 0000 0002' : '4242 4242 4242 4242';
      _expiry.text = '12/30';
      _cvv.text = '123';
      _holder.text = 'TEST KULLANICI';
      _error = null;
    });
  }

  Future<void> _pay() async {
    if (_busy) return;
    final scenario = testCardScenario(_number.text, _expiry.text, _cvv.text);
    if (scenario == null || _holder.text.trim().isEmpty) {
      setState(() => _error =
          'Yalnızca aşağıdaki örnek test kartlarını, 12/30 tarihini ve 123 test CVV kodunu kullan.');
      return;
    }
    FocusScope.of(context).unfocus();
    if (_scenario != scenario || _attempt == null) {
      _attempt = _attemptId();
      _scenario = scenario;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _api.request(_path,
              method: 'POST',
              data: {'attemptId': _attempt, 'scenario': scenario})
          as Map<String, dynamic>;
      if (!mounted) return;
      _number.clear();
      _expiry.clear();
      _cvv.clear();
      _holder.clear();
      setState(() {
        _result = result;
        _attempt = null;
        _data = _load();
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'İşlem sonucu alınamadı. Kayıtları yenileyip kontrol et veya aynı denemeyi tekrar gönder.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refund(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _api.request('$_path/$id/refund', method: 'PUT');
      if (mounted) {
        setState(() {
          _result = null;
          _data = _load();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'Test iade tamamlanamadı. Yenileyip tekrar kontrol et.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _number.dispose();
    _expiry.dispose();
    _cvv.dispose();
    _holder.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  String _money(dynamic amount) =>
      amount is num ? '${amount.toStringAsFixed(2)} ₺' : '—';

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Test ödeme'), actions: [
        IconButton(
            tooltip: 'Ödeme kayıtlarını yenile',
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh)),
      ]),
      body: SafeArea(
          child: FutureBuilder<Map<String, dynamic>>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Ödeme özeti yüklenemedi.'),
                    TextButton(
                        onPressed: _refresh, child: const Text('Tekrar dene')),
                  ]));
                }
                final data = snapshot.data;
                if (data == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows =
                    (data['payments'] as List).cast<Map<String, dynamic>>();
                return Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              Container(
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [
                                        Color(0xff486fd0),
                                        Color(0xff8c58bd)
                                      ]),
                                      borderRadius: BorderRadius.circular(28)),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.credit_card_rounded,
                                            size: 36, color: Colors.white),
                                        const SizedBox(height: 14),
                                        Text(data['title'] as String,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleLarge
                                                ?.copyWith(
                                                    color: Colors.white)),
                                        const SizedBox(height: 10),
                                        Text(_money(data['totalAmount']),
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                    color: Colors.white)),
                                        const SizedBox(height: 6),
                                        const Text('TEST İŞLEMİ · TRY',
                                            style:
                                                TextStyle(color: Colors.white)),
                                      ])),
                              const SizedBox(height: 16),
                              const Card(
                                  child: Padding(
                                      padding: EdgeInsets.all(16),
                                      child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Icon(Icons.science_outlined),
                                            SizedBox(width: 12),
                                            Expanded(
                                                child: Text(
                                                    'Test ödeme: Gerçek tahsilat yapılmaz. Yalnızca örnek kart bilgilerini kullan.')),
                                          ]))),
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(children: [
                                        _line('Kiralama bedeli',
                                            _money(data['rentalAmount'])),
                                        _line('Depozito',
                                            _money(data['depositAmount'])),
                                        const Divider(height: 24),
                                        _line('Test toplamı',
                                            _money(data['totalAmount'])),
                                      ]))),
                              AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 300),
                                  child: _result == null
                                      ? const SizedBox.shrink()
                                      : Card(
                                          key: ValueKey(_result!['id']),
                                          child: Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Column(children: [
                                                Icon(
                                                    _result!['status'] ==
                                                            'Succeeded'
                                                        ? Icons
                                                            .check_circle_outline
                                                        : Icons.cancel_outlined,
                                                    size: 42,
                                                    color: _result!['status'] ==
                                                            'Succeeded'
                                                        ? Colors.green
                                                        : Colors.deepOrange),
                                                const SizedBox(height: 8),
                                                Text(testPaymentStatus(
                                                    _result!['status']
                                                        as String)),
                                                const Text(
                                                    'Bu bir simülasyondur; para hareketi oluşmadı.'),
                                              ])))),
                              if (data['canPay'] == true) ...[
                                const SizedBox(height: 16),
                                Text('Test kartı',
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  OutlinedButton.icon(
                                      onPressed:
                                          _busy ? null : () => _fill(false),
                                      icon: const Icon(Icons.auto_fix_high),
                                      label: const Text(
                                          'Başarılı test kartını doldur')),
                                  TextButton(
                                      onPressed:
                                          _busy ? null : () => _fill(true),
                                      child:
                                          const Text('Reddedilen test kartı')),
                                ]),
                                const SizedBox(height: 12),
                                TextField(
                                    key: const Key('test-card-holder'),
                                    controller: _holder,
                                    enabled: !_busy,
                                    maxLength: 60,
                                    decoration: const InputDecoration(
                                        labelText: 'Test kartındaki ad',
                                        helperText: 'Örnek: TEST KULLANICI')),
                                const SizedBox(height: 12),
                                TextField(
                                    key: const Key('test-card-number'),
                                    controller: _number,
                                    enabled: !_busy,
                                    keyboardType: TextInputType.number,
                                    enableSuggestions: false,
                                    autocorrect: false,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9 ]'))
                                    ],
                                    maxLength: 19,
                                    decoration: const InputDecoration(
                                        labelText: 'Test kart numarası',
                                        helperText:
                                            '4242 4242 4242 4242 · Başarılı\n4000 0000 0000 0002 · Reddedilen',
                                        helperMaxLines: 4)),
                                const SizedBox(height: 12),
                                LayoutBuilder(builder: (context, constraints) {
                                  final fields = [
                                    TextField(
                                        key: const Key('test-card-expiry'),
                                        controller: _expiry,
                                        enabled: !_busy,
                                        keyboardType: TextInputType.datetime,
                                        maxLength: 5,
                                        decoration: const InputDecoration(
                                            labelText: 'Test son kullanım',
                                            helperText: '12/30',
                                            helperMaxLines: 2)),
                                    TextField(
                                        key: const Key('test-card-cvv'),
                                        controller: _cvv,
                                        enabled: !_busy,
                                        keyboardType: TextInputType.number,
                                        obscureText: true,
                                        maxLength: 3,
                                        decoration: const InputDecoration(
                                            labelText: 'Test CVV',
                                            helperText: '123')),
                                  ];
                                  return constraints.maxWidth < 380 ||
                                          MediaQuery.textScalerOf(context)
                                                  .scale(1) >
                                              1.3
                                      ? Column(children: [
                                          fields[0],
                                          const SizedBox(height: 12),
                                          fields[1]
                                        ])
                                      : Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                              Expanded(child: fields[0]),
                                              const SizedBox(width: 12),
                                              Expanded(child: fields[1])
                                            ]);
                                }),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                    onPressed: _busy ? null : _pay,
                                    icon: const Icon(Icons.science_outlined),
                                    label: Text(
                                        _busy
                                            ? 'Test işleniyor…'
                                            : 'Test ödemesini tamamla',
                                        textAlign: TextAlign.center)),
                              ] else if (rows.isEmpty)
                                const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text(
                                        'Test ödeme, ilan sahibi kiralamayı onayladıktan sonra kiracı tarafından yapılabilir.')),
                              if (_error != null)
                                Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text(_error!,
                                        style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error))),
                              const SizedBox(height: 20),
                              Text('Test işlem geçmişi',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              if (rows.isEmpty)
                                const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: Text('Henüz test ödeme kaydı yok.')),
                              for (final row in rows)
                                Card(
                                    child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(testPaymentStatus(
                                                  row['status'] as String)),
                                              Text(_money(row['totalAmount'])),
                                              Text(communityDate(context,
                                                  row['createdAtUtc'])),
                                              SelectableText(
                                                  'Test işlem no: ${row['id']}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall),
                                              if (data['canRefund'] == true &&
                                                  row['status'] == 'Succeeded')
                                                TextButton.icon(
                                                    onPressed: _busy
                                                        ? null
                                                        : () => _refund(
                                                            row['id']
                                                                as String),
                                                    icon:
                                                        const Icon(Icons.undo),
                                                    label: const Text(
                                                        'Tam test iadesi oluştur')),
                                            ]))),
                            ])));
              })));

  Widget _line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ]));
}
