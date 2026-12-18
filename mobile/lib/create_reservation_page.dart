import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'reservation_list_page.dart';
import 'services/api_client.dart';

class CreateReservationPage extends StatefulWidget {
  const CreateReservationPage(
      {required this.itemId, required this.itemName, this.api, super.key});
  final String itemId;
  final String itemName;
  final ReservationApi? api;
  @override
  State<CreateReservationPage> createState() => _CreateReservationPageState();
}

class _CreateReservationPageState extends State<CreateReservationPage> {
  late final ReservationApi _api =
      widget.api ?? ReservationApi(baseUrl: ApiClient().serverBaseUrl);
  DateTimeRange? _dates;
  bool _busy = false;
  Future<void> _choose() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final dates = await showDateRangePicker(
        context: context,
        firstDate: now,
        lastDate: DateTime(now.year + 1, now.month, now.day),
        initialDateRange: _dates);
    if (dates != null && mounted) setState(() => _dates = dates);
  }

  Future<void> _submit() async {
    if (_busy || _dates == null) return;
    setState(() => _busy = true);
    try {
      await _api.create(
          itemId: widget.itemId, start: _dates!.start, end: _dates!.end);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rezervasyon talebiniz oluşturuldu.')));
      await Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => ReservationListPage(api: _api)));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(error is ReservationApiException
                ? error.message
                : 'Sunucuya ulaşılamadı. Yeniden deneyin.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Rezervasyon talebi')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text(widget.itemName,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          const Text(
              'Başlangıç ve iade günleri dahildir. Talep gönderilirken güncel müsaitlik kontrol edilir.'),
          const SizedBox(height: 16),
          ListTile(
              title: Text(_dates == null
                  ? 'Tarih seçin'
                  : '${_dates!.start.day}.${_dates!.start.month}.${_dates!.start.year} – ${_dates!.end.day}.${_dates!.end.month}.${_dates!.end.year}'),
              onTap: _busy ? null : _choose,
              trailing: const Icon(Icons.date_range)),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: _busy || _dates == null ? null : _submit,
              child:
                  Text(_busy ? 'Gönderiliyor…' : 'Rezervasyon talebi gönder')),
        ]),
      );
}
