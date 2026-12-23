import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'community_api.dart';

const categoryChartColors = [
  Color(0xff647ee1),
  Color(0xff9866c4),
  Color(0xff6bacc3),
  Color(0xff858ca7),
  Color(0xff424f9f),
  Color(0xffc1a2e0)
];

class AdminCategoryChart extends StatelessWidget {
  const AdminCategoryChart({required this.rows, super.key});
  final List<Json> rows;
  @override
  Widget build(BuildContext context) {
    final counts =
        rows.map((r) => (r['count'] as num? ?? 0).toDouble()).toList();
    final total = counts.fold<double>(0, (a, b) => a + b);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Kategori dağılımı',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text('Tüm ilanlar; aktif ve pasif dahil'),
                  if (total == 0)
                    const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Henüz ilan kaydı yok.'))
                  else ...[
                    const SizedBox(height: 16),
                    Center(
                        child: SizedBox(
                            width: 220,
                            height: 220,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              Positioned.fill(
                                  child: Semantics(
                                      label:
                                          'İlanların kategorilere göre halka grafiği',
                                      child: CustomPaint(
                                          key: const ValueKey('category-donut'),
                                          painter:
                                              CategoryDonutPainter(counts)))),
                              SizedBox(
                                  width: 125,
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                                total.toStringAsFixed(0),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .headlineMedium)),
                                        const Text('ilan',
                                            textAlign: TextAlign.center),
                                      ])),
                            ]))),
                    const SizedBox(height: 16),
                    for (var i = 0; i < rows.length; i++)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                    padding: const EdgeInsets.only(
                                        top: 5, right: 10),
                                    child: Container(
                                        width: 10,
                                        height: 16,
                                        decoration: BoxDecoration(
                                            color: categoryChartColors[
                                                i % categoryChartColors.length],
                                            borderRadius:
                                                BorderRadius.circular(4)))),
                                Expanded(
                                    child: Text(
                                        '${rows[i]['name']}: ${counts[i].toStringAsFixed(0)} ilan (%${(counts[i] / total * 100).toStringAsFixed(1)})')),
                              ])),
                  ],
                ])));
  }
}

class CategoryDonutPainter extends CustomPainter {
  CategoryDonutPainter(this.counts);
  final List<double> counts;
  @override
  void paint(Canvas canvas, Size size) {
    final total = counts.fold<double>(0, (a, b) => a + b);
    if (total <= 0) return;
    final stroke = math.min(size.width, size.height) * .18;
    final circle = (Offset.zero & size).deflate(stroke / 2 + 2);
    var start = -math.pi / 2;
    for (var i = 0; i < counts.length; i++) {
      if (counts[i] <= 0) continue;
      final sweep = counts[i] / total * math.pi * 2;
      canvas.drawArc(
          circle,
          start,
          math.max(0, sweep - .018),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..color = categoryChartColors[i % categoryChartColors.length]);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant CategoryDonutPainter old) =>
      old.counts != counts;
}

class AdminCityChart extends StatefulWidget {
  const AdminCityChart({required this.rows, super.key});
  final List<Json> rows;
  @override
  State<AdminCityChart> createState() => _AdminCityChartState();
}

class _AdminCityChartState extends State<AdminCityChart> {
  bool _all = false;
  String _city(dynamic value) {
    final name = '$value'.trim();
    if (name.isEmpty) return 'Belirtilmemiş';
    return name
        .split(' ')
        .map((part) => part.isEmpty
            ? ''
            : '${part[0] == 'i' ? 'İ' : part[0] == 'ı' ? 'I' : part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final rows = List<Json>.of(widget.rows)
      ..sort((a, b) => (b['count'] as num).compareTo(a['count'] as num));
    final total = rows.fold<num>(0, (sum, r) => sum + (r['count'] as num));
    final max = rows.isEmpty ? 0 : (rows.first['count'] as num);
    final shown = _all ? rows : rows.take(5);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Şehirlere göre ilanlar',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text('İlan sayısına göre en çoktan en aza'),
                  if (total == 0)
                    const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Henüz şehir istatistiği yok.')),
                  for (final row in shown)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  '${_city(row['city'])}: ${row['count']} ilan',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(
                                  'Aktif: ${row['activeCount'] ?? 0} · Pasif: ${row['inactiveCount'] ?? 0} · %${total == 0 ? '0' : ((row['count'] as num) / total * 100).toStringAsFixed(1)}'),
                              const SizedBox(height: 6),
                              Semantics(
                                  label:
                                      '${_city(row['city'])}, ${row['count']} ilan',
                                  child: LinearProgressIndicator(
                                      key: ValueKey('city-bar-${row['city']}'),
                                      value: max == 0
                                          ? 0
                                          : (row['count'] as num) / max,
                                      minHeight: 12,
                                      borderRadius: BorderRadius.circular(8),
                                      color: const Color(0xff6876cd),
                                      backgroundColor:
                                          const Color(0xffe1dfef))),
                            ])),
                  if (rows.length > 5)
                    TextButton(
                        onPressed: () => setState(() => _all = !_all),
                        child: Text(_all
                            ? 'İlk 5 şehri göster'
                            : 'Tüm şehirleri göster')),
                ])));
  }
}
