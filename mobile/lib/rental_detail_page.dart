import 'package:flutter/material.dart';
import 'reservation_api.dart';
import 'rental_evidence_page.dart';
import 'item_detail_page.dart';
import 'item_api.dart';
import 'services/api_client.dart';
import 'share_ui.dart';
import 'test_payment_page.dart';

class RentalDetailPage extends StatefulWidget {
  const RentalDetailPage(
      {required this.id, required this.session, this.api, super.key});
  final String id;
  final ApiClient session;
  final ReservationApi? api;
  @override
  State<RentalDetailPage> createState() => _RentalDetailPageState();
}

class _RentalDetailPageState extends State<RentalDetailPage> {
  late final api = widget.api ??
      ReservationApi(
          baseUrl: widget.session.serverBaseUrl, session: widget.session);
  late Future<Map<String, dynamic>> future = api.getReservation(widget.id);
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Kiralama detayı'), actions: [
          IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() {
                    future = api.getReservation(widget.id);
                  }))
        ]),
        body: FutureBuilder<Map<String, dynamic>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Kiralama yüklenemedi.'),
                  TextButton(
                      onPressed: () => setState(() {
                            future = api.getReservation(widget.id);
                          }),
                      child: const Text('Tekrar dene'))
                ]));
              }
              final row = snapshot.data;
              if (row == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView(padding: const EdgeInsets.all(20), children: [
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(row['itemTitle'] as String? ?? 'Eşya',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall),
                              const SizedBox(height: 12),
                              Text(rentalStatusLabel(row['status'] as String)),
                              const SizedBox(height: 12),
                              Text(
                                  '${friendlyDate(row['startDate'])} – ${friendlyDate(row['endDate'])}'),
                              const Divider(height: 28),
                              for (final field in {
                                'agreedDailyPrice': 'Anlaşılan günlük ücret',
                                'agreedDepositAmount': 'Depozito',
                                'totalPrice': 'Toplam kiralama bedeli'
                              }.entries)
                                if (row[field.key] is num)
                                  Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: Text(
                                          '${field.value}: ${(row[field.key] as num).toStringAsFixed(2)} ₺')),
                              Text(row['isRenter'] == true
                                  ? 'Rolün: Kiracı'
                                  : 'Rolün: İlan sahibi'),
                              const SizedBox(height: 12),
                              SelectableText('Kiralama no: ${row['id']}',
                                  style: Theme.of(context).textTheme.bodySmall),
                            ]))),
                const SizedBox(height: 16),
                FilledButton.icon(
                    icon: const Icon(Icons.credit_card_outlined),
                    label: const Text('Test ödeme ve işlem geçmişi'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => TestPaymentPage(
                                reservationId: widget.id,
                                session: widget.session)))),
                const SizedBox(height: 12),
                FilledButton.icon(
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Teslim, iade ve fotoğraflar'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => RentalEvidencePage(
                                reservationId: widget.id,
                                status: row['status'] as String,
                                api: api)))),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('İlanı görüntüle'),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => ItemDetailPage(
                                itemId: row['itemId'] as String,
                                api: ItemApi(session: widget.session))))),
              ]);
            }),
      );
}
