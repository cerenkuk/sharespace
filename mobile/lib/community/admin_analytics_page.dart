import 'package:flutter/material.dart';
import 'community_api.dart';
import 'admin_activity_charts.dart';

class AdminAnalyticsPage extends StatefulWidget {
  const AdminAnalyticsPage({required this.api, super.key});
  final CommunityApi api;
  @override
  State<AdminAnalyticsPage> createState() => _AdminAnalyticsPageState();
}

class _AdminAnalyticsPageState extends State<AdminAnalyticsPage> {
  late DateTimeRange _range;
  String _interval = 'day';
  late Future<Json> _data;

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    final today = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(
        start: today.subtract(const Duration(days: 29)), end: today);
    _load();
  }

  void _load() {
    _data = widget.api.object(
        'admin/analytics?from=${_date(_range.start)}&to=${_date(_range.end)}&interval=$_interval');
  }

  Future<void> _pickRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
      helpText: 'En fazla 367 gün seçin (UTC)',
    );
    if (!mounted || range == null) return;
    if (range.end.difference(range.start).inDays > 366) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('En fazla 367 günlük aralık seçin.')));
      return;
    }
    setState(() {
      _range = range;
      _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Yönetici grafikleri')),
        body: SafeArea(
            child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextButton.icon(
              onPressed: _pickRange,
              icon: const Icon(Icons.date_range),
              label:
                  Text('${_date(_range.start)} – ${_date(_range.end)} (UTC)'),
            ),
            Wrap(spacing: 8, children: [
              for (final entry in {'day': 'Günlük', 'month': 'Aylık'}.entries)
                ChoiceChip(
                    label: Text(entry.value),
                    selected: _interval == entry.key,
                    onSelected: (_) => setState(() {
                          _interval = entry.key;
                          _load();
                        })),
            ]),
            FutureBuilder<Json>(
                future: _data,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(
                        child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator()));
                  }
                  if (snapshot.hasError) {
                    return Column(children: [
                      Text(communityError(snapshot.error!)),
                      TextButton(
                          onPressed: () => setState(_load),
                          child: const Text('Tekrar dene')),
                    ]);
                  }
                  final rows =
                      (snapshot.requireData['series'] as List).cast<Json>();
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                            'Seçilen tarihlerde oluşturulan kayıtlar. Sıfır kayıtlı günler dahildir.'),
                        for (final metric in {
                          'users': 'Yeni kullanıcı',
                          'listings': 'Yeni ilan',
                          'rentals': 'Yeni kiralama',
                          'testPaymentCount': 'Test ödeme denemeleri',
                          'testPaidAmount': 'Test ödeme tutarı (₺)',
                          'testRefundedAmount': 'Test iade tutarı (₺)'
                        }.entries)
                          AdminActivityChart(
                              rows: rows,
                              metric: metric.key,
                              title: metric.value,
                              interval: _interval),
                      ]);
                }),
          ],
        )),
      );
}
