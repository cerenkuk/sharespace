import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'community_api.dart';

class AdminActivityChart extends StatelessWidget {
  const AdminActivityChart(
      {required this.rows,
      required this.metric,
      required this.title,
      this.showDetails = true,
      this.interval = 'day',
      super.key});
  final List<Json> rows;
  final String metric;
  final String title;
  final bool showDetails;
  final String interval;

  String _date(dynamic value) {
    final date = DateTime.tryParse('$value');
    return date == null
        ? '$value'
        : '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final values =
        rows.map((r) => (r[metric] as num? ?? 0).toDouble()).toList();
    final total = values.fold<double>(0, (a, b) => a + b);
    final money = metric.endsWith('Amount');
    final label =
        money ? '${total.toStringAsFixed(2)} ₺' : total.toStringAsFixed(0);
    final color = metric == 'listings'
        ? const Color(0xff8056bd)
        : const Color(0xff526dd1);
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text('Toplam: $label',
                      key: ValueKey('activity-total-$metric')),
                  if (metric.startsWith('test'))
                    const Text(
                        'Yalnızca test kayıtlarıdır; gerçek gelir değildir.'),
                  const SizedBox(height: 12),
                  if (values.any((v) => v > 0))
                    Semantics(
                        label:
                            '$title sütun grafiği. Toplam $label. Ayrıntılı değerler kayıt listesinde.',
                        child: LayoutBuilder(builder: (context, box) {
                          final scale = MediaQuery.textScalerOf(context);
                          double labelWidth(double value) {
                            final painter = TextPainter(
                                text: TextSpan(
                                    text: value.toStringAsFixed(
                                        value % 1 == 0 ? 0 : 1),
                                    style: const TextStyle(
                                        fontFamily: 'sans-serif',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700)),
                                textDirection: TextDirection.ltr,
                                textScaler: scale)
                              ..layout();
                            return painter.width;
                          }

                          final slot = math.max(
                              scale.scale(11) * 3.5,
                              values.map(labelWidth).fold<double>(0, math.max) +
                                  14);
                          final width = math.max(box.maxWidth,
                              rows.length * slot + scale.scale(50));
                          return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              reverse: true,
                              child: SizedBox(
                                  width: width,
                                  height: showDetails ? 220 : 190,
                                  child: CustomPaint(
                                      key: ValueKey('activity-bars-$metric'),
                                      painter:
                                          ActivityBarsPainter(values, color,
                                              labels: rows.map((r) {
                                                final date = DateTime.tryParse(
                                                    '${r['date']}');
                                                if (date == null) {
                                                  return '${r['date']}';
                                                }
                                                const months = [
                                                  'Oca',
                                                  'Şub',
                                                  'Mar',
                                                  'Nis',
                                                  'May',
                                                  'Haz',
                                                  'Tem',
                                                  'Ağu',
                                                  'Eyl',
                                                  'Eki',
                                                  'Kas',
                                                  'Ara'
                                                ];
                                                return interval == 'month'
                                                    ? months[date.month - 1]
                                                    : '${date.day}.${date.month}';
                                              }).toList(),
                                              textScaler: scale))));
                        }))
                  else
                    const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Text('Seçilen tarihlerde kayıt yok.',
                            textAlign: TextAlign.center)),
                  if (rows.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          Text(_date(rows.first['date'])),
                          Text(_date(rows.last['date'])),
                        ]),
                  ],
                  if (showDetails && rows.isNotEmpty)
                    ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Tarih ve değer ayrıntıları'),
                        children: [
                          for (final row in rows)
                            ListTile(
                                dense: true,
                                title: Text(_date(row['date'])),
                                subtitle: Text(
                                    '${row[metric] ?? 0}${money ? ' ₺' : ''}'))
                        ]),
                ])));
  }
}

class ActivityBarsPainter extends CustomPainter {
  ActivityBarsPainter(this.values, this.color,
      {this.labels = const [], this.textScaler = TextScaler.noScaling});
  final List<double> values;
  final Color color;
  final List<String> labels;
  final TextScaler textScaler;
  @override
  void paint(Canvas canvas, Size size) {
    final maximum = values.fold<double>(0, math.max);
    if (maximum <= 0 || values.isEmpty) return;
    TextPainter text(String value, {bool bold = false}) => TextPainter(
        text: TextSpan(
            text: value,
            style: TextStyle(
                fontFamily: 'sans-serif',
                fontSize: 11,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: const Color(0xff37415d))),
        textDirection: TextDirection.ltr,
        textScaler: textScaler)
      ..layout();
    String tick(double v) => v >= 1000000
        ? '${(v / 1000000).toStringAsFixed(1)}M'
        : v >= 1000
            ? '${(v / 1000).toStringAsFixed(1)}k'
            : v.toStringAsFixed(v < 4 ? 1 : 0);
    final left = text(tick(maximum)).width + 10;
    final top = text('0').height + 8;
    final bottom = size.height - text('Ara').height - 12;
    final height = bottom - top;
    final grid = Paint()
      ..color = const Color(0xffd7dbea)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + height * i / 3;
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final label = text(tick(maximum * (3 - i) / 3));
      label.paint(canvas, Offset(left - label.width - 7, y - label.height / 2));
    }
    final step = (size.width - left) / values.length;
    final paint = Paint()
      ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color, color.withValues(alpha: .6)])
          .createShader(Offset.zero & size);
    for (var i = 0; i < values.length; i++) {
      final barHeight = (values[i] / maximum * height).clamp(0.0, height);
      final gap = math.min(3.0, step * .16);
      final rect = Rect.fromLTWH(left + i * step + gap, bottom - barHeight,
          math.max(.5, step - 2 * gap), barHeight);
      if (values[i] > 0) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(7)), paint);
      }
      final value = text(values[i].toStringAsFixed(values[i] % 1 == 0 ? 0 : 1),
          bold: true);
      value.paint(
          canvas,
          Offset(left + (i + .5) * step - value.width / 2,
              bottom - barHeight - value.height - 4));
      if (i < labels.length) {
        final label = text(labels[i]);
        label.paint(canvas,
            Offset(left + (i + .5) * step - label.width / 2, bottom + 8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant ActivityBarsPainter old) =>
      old.values != values ||
      old.color != color ||
      old.labels != labels ||
      old.textScaler != textScaler;
}

class AdminDashboardCharts extends StatefulWidget {
  const AdminDashboardCharts({required this.api, super.key});
  final CommunityApi api;
  @override
  State<AdminDashboardCharts> createState() => _AdminDashboardChartsState();
}

class _AdminDashboardChartsState extends State<AdminDashboardCharts> {
  String _metric = 'users';
  late Future<Json> _data = _load();
  Future<Json> _load() {
    final now = DateTime.now().toUtc();
    final last = DateTime.utc(now.year, now.month, now.day);
    final first = DateTime.utc(last.year, last.month - 5, 1);
    String date(DateTime d) => d.toIso8601String().split('T').first;
    return widget.api.object(
        'admin/analytics?from=${date(first)}&to=${date(last)}&interval=month');
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Son 6 ayın grafikleri',
            style: Theme.of(context).textTheme.titleLarge),
        const Text('UTC tarihine göre yeni kayıtlar'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final entry in {
            'users': 'Kullanıcılar',
            'listings': 'İlanlar',
            'rentals': 'Kiralamalar'
          }.entries)
            ChoiceChip(
                label: Text(entry.value),
                selected: _metric == entry.key,
                onSelected: (_) => setState(() => _metric = entry.key)),
        ]),
        FutureBuilder<Json>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Column(children: [
                  const Text('Grafikler şu anda yüklenemedi.'),
                  TextButton(
                      onPressed: () => setState(() => _data = _load()),
                      child: const Text('Grafikleri tekrar yükle')),
                ]);
              }
              if (!snapshot.hasData) {
                return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()));
              }
              return AdminActivityChart(
                  rows: (snapshot.requireData['series'] as List).cast<Json>(),
                  metric: _metric,
                  title: {
                    'users': 'Yeni kullanıcılar',
                    'listings': 'Yeni ilanlar',
                    'rentals': 'Yeni kiralamalar'
                  }[_metric]!,
                  interval: 'month',
                  showDetails: false);
            }),
      ]);
}
