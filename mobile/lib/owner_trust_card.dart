import 'package:flutter/material.dart';
import 'item_api.dart';

class OwnerTrustCard extends StatefulWidget {
  const OwnerTrustCard({required this.api, required this.ownerId, super.key});
  final ItemApi api;
  final String ownerId;
  @override
  State<OwnerTrustCard> createState() => _OwnerTrustCardState();
}

class _OwnerTrustCardState extends State<OwnerTrustCard> {
  late Future<Map<String, dynamic>> _trust =
      widget.api.ownerTrust(widget.ownerId);
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: FutureBuilder<Map<String, dynamic>>(
              future: _trust,
              builder: (context, snapshot) {
                final data = snapshot.data;
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.verified_user_outlined,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(data?['name'] as String? ?? 'İlan sahibi',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 4),
                            if (snapshot.hasError) ...[
                              const Text('Güven puanı şu anda yüklenemedi.'),
                              TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _trust =
                                          widget.api.ownerTrust(widget.ownerId);
                                    });
                                  },
                                  child: const Text('Tekrar dene')),
                            ] else if (data == null)
                              const Text('Güven puanı yükleniyor…')
                            else ...[
                              Text(data['score'] == null
                                  ? 'Güven puanı: Yetersiz veri'
                                  : 'Güven puanı: ${data['score']} / 100 · ${data['label']}'),
                              Text(
                                  '${data['completedRentals']} tamamlanmış kiralama'),
                              if (data['score'] == null)
                                Text(
                                    'Puan için en az ${data['minimumCompleted'] ?? 3} tamamlanmış kiralama gerekir.'),
                            ],
                          ])),
                    ]);
              })));
}
