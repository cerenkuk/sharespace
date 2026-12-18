import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'reservation_api.dart';
import 'reservation_list_page.dart';
import 'incoming_requests_page.dart';
import 'share_ui.dart';

void main() => runApp(const ShareSpaceApp());

class ShareSpaceApp extends StatelessWidget {
  const ShareSpaceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShareSpace',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
                seedColor: sharePrimary, surface: const Color(0xFFF6F5FC))
            .copyWith(primary: sharePrimary, onPrimary: Colors.white),
        scaffoldBackgroundColor: const Color(0xFFF6F5FC),
        appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFF6F5FC),
            foregroundColor: shareInk,
            centerTitle: false,
            scrolledUnderElevation: 0),
        cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFE8E4F1)))),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, 50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)))),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13)))),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFFF6F5FC),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: const BorderSide(color: Color(0xFFE1DCED)))),
        snackBarTheme:
            const SnackBarThemeData(behavior: SnackBarBehavior.floating),
        useMaterial3: true,
      ),
      home: const CreateReservationPage(
        itemId: '00000000-0000-0000-0000-000000000001',
        itemName: 'Deneme eşyası',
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
      helpText: 'Kiralama tarihlerini seçin',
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
      appBar: AppBar(
          title: const Text('ShareSpace',
              style:
                  TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          actions: [
            IconButton(
                tooltip: 'Rezervasyonlarım',
                icon: const Icon(Icons.receipt_long),
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const ReservationListPage()));
                }),
          ]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF333464), Color(0xFF7761CD)])),
                child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.all_inclusive,
                          size: 30, color: Color(0xFFD9CEFF)),
                      SizedBox(height: 14),
                      Text('Paylaş. Kullan.\nGeri getir.',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.15)),
                      SizedBox(height: 10),
                      Text('Kiralama sürecin, adım adım tek yerde.',
                          style:
                              TextStyle(color: Color(0xFFE9E3FF), height: 1.4)),
                    ])),
            const SizedBox(height: 20),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const ReservationListPage())),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Kiralamalarım ve fotoğraflarım')),
            const SizedBox(height: 20),
            SectionCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Align(
                      alignment: Alignment.centerLeft,
                      child: Chip(
                          label: Text('YENİ REZERVASYON'),
                          avatar: Icon(Icons.add, size: 18))),
                  const SizedBox(height: 12),
                  Text(
                    widget.itemName,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tarihleri seç, eşya sahibine talep gönder.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.date_range_outlined),
                      title: Text(
                        range == null ? 'Tarih seçin' : _formatRange(range),
                      ),
                      subtitle:
                          const Text('Başlangıç ve iade günleri dahildir'),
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
                    label: const Text('Rezervasyon talebi gönder'),
                  ),
                ])),
            const SizedBox(height: 8),
            const Text('EŞYA SAHİBİ İŞLEMLERİ',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: Colors.black54)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const IncomingRequestsPage())),
                icon: const Icon(Icons.move_to_inbox_outlined),
                label: const Text('Gelen talepler ve QR okutma')),
            const SizedBox(height: 18),
            const Text(
                'Deneme alanı · Bu sürümde kiracı ve eşya sahibi akışlarını aynı cihazda deneyebilirsin.',
                style: TextStyle(
                    fontSize: 12, color: Colors.black54, height: 1.5)),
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
