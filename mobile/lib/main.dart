import 'package:flutter/material.dart';
import 'reservation_api.dart';

void main() => runApp(const ShareSpaceApp());

class ShareSpaceApp extends StatelessWidget {
  const ShareSpaceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShareSpace',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF286B9E)),
        useMaterial3: true,
      ),
      home: const CreateReservationPage(
        itemId: '00000000-0000-0000-0000-000000000001',
        itemName: 'Demo equipment',
      ),
    );
  }
}

class CreateReservationPage extends StatefulWidget {
  const CreateReservationPage({
    required this.itemId,
    required this.itemName,
    super.key,
  });

  final String itemId;
  final String itemName;

  @override
  State<CreateReservationPage> createState() => _CreateReservationPageState();
}

class _CreateReservationPageState extends State<CreateReservationPage> {
  DateTimeRange? _selectedRange;
  bool _submitting = false;

  Future<void> _selectDates() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final range = await showDateRangePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 1, now.month, now.day),
      initialDateRange: _selectedRange,
      helpText: 'Select rental dates',
    );
    if (range != null && mounted) setState(() => _selectedRange = range);
  }

  Future<void> _submit() async {
    if (_selectedRange == null || _submitting) return;
    setState(() => _submitting = true);

    final range = _selectedRange!;
    try {
      final api = ReservationApi(
        baseUrl: const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: 'http://10.0.2.2:5125',
        ),
      );
      await api.create(
        itemId: widget.itemId,
        renterId: const String.fromEnvironment(
          'DEMO_RENTER_ID',
          defaultValue: '00000000-0000-0000-0000-000000000002',
        ),
        start: range.start,
        end: range.end,
      );
      if (!mounted) return;
      setState(() => _selectedRange = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rezervasyon talebiniz oluşturuldu.')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is ReservationApiException
          ? error.message
          : 'Sunucuya ulaşılamadı. Bağlantınızı kontrol edin.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _selectedRange;
    return Scaffold(
      appBar: AppBar(title: const Text('Request reservation')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              widget.itemName,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Choose the dates you need this item. Availability will be checked before the request is created.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Card(
              child: ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: Text(
                  range == null ? 'Select dates' : _formatRange(range),
                ),
                subtitle: const Text('Start and return dates are inclusive'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _selectDates,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: range == null || _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined),
              label: const Text('Send reservation request'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatRange(DateTimeRange range) {
    String format(DateTime date) =>
        '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
    return '${format(range.start)} - ${format(range.end)}';
  }
}
