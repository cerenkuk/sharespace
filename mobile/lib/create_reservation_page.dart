import 'item_api.dart';
import 'share_ui.dart';
import 'availability.dart';
import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'reservation_list_page.dart';
import 'services/api_client.dart';

class CreateReservationPage extends StatefulWidget {
  const CreateReservationPage(
      {required this.itemId,
      required this.itemName,
      this.api,
      this.itemApi,
      this.initialDates,
      this.blockedDates = const [],
      super.key});
  final String itemId;
  final String itemName;
  final ReservationApi? api;
  final ItemApi? itemApi;
  final DateTimeRange? initialDates;
  final List<UnavailablePeriod> blockedDates;
  @override
  State<CreateReservationPage> createState() => _CreateReservationPageState();
}

class _CreateReservationPageState extends State<CreateReservationPage> {
  late final ReservationApi _api =
      widget.api ?? ReservationApi(baseUrl: ApiClient().serverBaseUrl);
  late DateTimeRange? _dates = widget.initialDates;
  bool _busy = false;
  Future<void> _choose() async {
    final now = istanbulToday();
    final dates = await showDateRangePicker(
        context: context,
        firstDate: now,
        lastDate: DateTime(now.year + 1, now.month, now.day),
        initialDateRange: _dates != null &&
                canBookDates(_dates!.start, _dates!.end, widget.blockedDates,
                    today: now)
            ? _dates
            : null,
        selectableDayPredicate: (day, start, end) => canBookDates(
            start != null && !day.isBefore(start) ? start : day,
            day,
            widget.blockedDates,
            today: now));
    if (dates != null && mounted) setState(() => _dates = dates);
  }

  Future<void> _submit() async {
    if (_busy || _dates == null) return;
    if (!canBookDates(_dates!.start, _dates!.end, widget.blockedDates)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Geçmiş veya dolu tarihler için rezervasyon yapılamaz. Yeni bir tarih seçin.')));
      return;
    }
    setState(() => _busy = true);
    try {
      final detail = await (widget.itemApi ?? ItemApi(baseUrl: _api.baseUrl))
          .getItemDetail(widget.itemId);
      if (!mounted) return;
      if (!detail.canReserve ||
          !canBookDates(_dates!.start, _dates!.end, detail.blockedDates)) {
        throw const ReservationApiException(
            'İlan bu tarihler için artık müsait değil. Tarihleri yeniden seçin.');
      }
      final days = DateTime.utc(
                  _dates!.end.year, _dates!.end.month, _dates!.end.day)
              .difference(DateTime.utc(
                  _dates!.start.year, _dates!.start.month, _dates!.start.day))
              .inDays +
          1;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Rezervasyon özeti'),
                  content: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(detail.title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        Text(
                            '${friendlyDate(_dates!.start.toIso8601String())} – ${friendlyDate(_dates!.end.toIso8601String())}'),
                        Text('$days gün · başlangıç ve iade dahil'),
                        const Divider(height: 24),
                        Text(
                            'Günlük ücret: ${detail.dailyPrice.toStringAsFixed(2)} ₺'),
                        const SizedBox(height: 8),
                        Text(
                            'Toplam kiralama bedeli: ${(days * detail.dailyPrice).toStringAsFixed(2)} ₺',
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(
                            'Depozito: ${detail.depositAmount.toStringAsFixed(2)} ₺'),
                        const SizedBox(height: 12),
                        const Text(
                            'Depozito kiralama bedelinden ayrıdır. Bu işlem kiralama talebi oluşturur; ödeme alınmaz.'),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Vazgeç')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Talebi gönder'))
                  ]));
      if (confirmed != true || !mounted) return;
      await _api.create(
          itemId: widget.itemId,
          start: _dates!.start,
          end: _dates!.end,
          expectedDailyPrice: detail.dailyPrice,
          expectedDepositAmount: detail.depositAmount);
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
