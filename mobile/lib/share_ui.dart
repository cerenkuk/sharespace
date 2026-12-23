import 'package:flutter/material.dart';

const sharePrimary = Color(0xFF6253C7);
const shareInk = Color(0xFF252547);

String rentalStatusLabel(String status) =>
    const {
      'Pending': 'Onay bekliyor',
      'Approved': 'Teslime hazır',
      'Active': 'Kiralama sürüyor',
      'Completed': 'Tamamlandı',
      'Rejected': 'Reddedildi',
      'Cancelled': 'İptal edildi',
    }[status] ??
    'Durum bilinmiyor';

String friendlyDate(String value, {bool time = false}) {
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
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
  final result = '${date.day} ${months[date.month - 1]} ${date.year}';
  return time
      ? '$result · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}'
      : result;
}

class RentalHeading extends StatelessWidget {
  const RentalHeading(
      {required this.title, required this.status, this.icon, super.key});
  final String title;
  final String status;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final heading =
            Text(title, style: Theme.of(context).textTheme.titleLarge);
        if (box.maxWidth < 440 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.2) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: sharePrimary),
                  const SizedBox(height: 8)
                ],
                heading,
                const SizedBox(height: 8),
                StatusBadge(status),
              ]);
        }
        return Row(children: [
          if (icon != null) ...[
            Icon(icon, color: sharePrimary),
            const SizedBox(width: 8)
          ],
          Expanded(child: heading),
          const SizedBox(width: 12),
          StatusBadge(status),
        ]);
      });
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'Pending' => const Color(0xFF8A5A16),
      'Rejected' || 'Cancelled' => const Color(0xFF9B4343),
      'Completed' => const Color(0xFF16785E),
      'Active' => const Color(0xFF3567A4),
      _ => sharePrimary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(9)),
      child: Text(rentalStatusLabel(status),
          style: TextStyle(
              color: color, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      Card(child: Padding(padding: const EdgeInsets.all(18), child: child));
}

class InfoPanel extends StatelessWidget {
  const InfoPanel(
      {required this.message, this.title, this.warning = false, super.key});
  final String message;
  final String? title;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final color = warning ? const Color(0xFF8A5A16) : sharePrimary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(warning ? Icons.info_outline : Icons.check_circle_outline,
            color: color, size: 21),
        const SizedBox(width: 10),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null)
            Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(title!,
                    style:
                        TextStyle(color: color, fontWeight: FontWeight.w700))),
          Text(message, style: TextStyle(color: color, height: 1.4)),
        ])),
      ]),
    );
  }
}

class RentalProgress extends StatelessWidget {
  const RentalProgress(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final current = switch (status) { 'Active' => 1, 'Completed' => 3, _ => 0 };
    const labels = ['Teslim', 'Kullanım', 'İade'];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < labels.length; i++)
        Expanded(
            child: Column(children: [
          Row(children: [
            Expanded(
                child: Container(
                    height: 2,
                    color: i == 0
                        ? Colors.transparent
                        : i <= current
                            ? sharePrimary
                            : const Color(0xFFE1DDED))),
            Container(
                width:
                    MediaQuery.textScalerOf(context).scale(14) > 20 ? 44 : 30,
                height:
                    MediaQuery.textScalerOf(context).scale(14) > 20 ? 44 : 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        i <= current ? sharePrimary : const Color(0xFFEFECF8)),
                child: i < current
                    ? const Icon(Icons.check, size: 18, color: Colors.white)
                    : Text('${i + 1}',
                        style: TextStyle(
                            color: i <= current ? Colors.white : shareInk,
                            fontWeight: FontWeight.w700))),
            Expanded(
                child: Container(
                    height: 2,
                    color: i == 2
                        ? Colors.transparent
                        : i < current
                            ? sharePrimary
                            : const Color(0xFFE1DDED))),
          ]),
          const SizedBox(height: 7),
          Text(labels[i],
              style: TextStyle(
                  fontSize: 12, color: i <= current ? sharePrimary : shareInk)),
        ])),
    ]);
  }
}
