import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'reservation_api.dart';
import 'object_region_page.dart';

class RentalEvidencePage extends StatefulWidget {
  const RentalEvidencePage(
      {required this.reservationId, required this.status, super.key});
  final String reservationId;
  final String status;
  @override
  State<RentalEvidencePage> createState() => _RentalEvidencePageState();
}

class _RentalEvidencePageState extends State<RentalEvidencePage> {
  final _api = ReservationApi(
      baseUrl: const String.fromEnvironment('API_BASE_URL',
          defaultValue: 'http://10.0.2.2:5125'));
  final _description = TextEditingController();
  bool _busy = false;
  bool _loading = true;
  String? _status;
  String? _message;
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _comparison;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final reservation = await _api.getReservation(widget.reservationId);
      final data = await _api.evidence(widget.reservationId);
      if (mounted) {
        setState(() {
          _status = reservation['status'] as String;
          _data = data;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _status = null;
          _message = 'Güncel kiralama durumu alınamadı. Yenilemeyi deneyin.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() => _message = success);
      await _refresh();
    } catch (error) {
      if (mounted) {
        setState(() => _message = error is ReservationApiException
            ? error.message
            : 'İşlem tamamlanamadı. Sunucu bağlantısını kontrol edin.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _photo(ImageSource source) async {
    await _run(() async {
      final image = await ImagePicker()
          .pickImage(source: source, imageQuality: 85, maxWidth: 2000);
      if (image == null) return;
      await _api.uploadPhoto(widget.reservationId,
          _status == 'Approved' ? 'Delivery' : 'Return', image.path);
    }, 'Fotoğraf işlemi tamamlandı.');
  }

  Future<void> _compare(List<dynamic> photos) async {
    // The API compares the latest pair; bind selections to those exact photo IDs.
    final sorted = List<dynamic>.of(photos)
      ..sort((a, b) => DateTime.parse(b['createdAtUtc'] as String)
          .compareTo(DateTime.parse(a['createdAtUtc'] as String)));
    final before = sorted.firstWhere((p) => p['purpose'] == 0);
    final after = sorted.firstWhere((p) => p['purpose'] == 1);
    Future<Map<String, dynamic>?> select(dynamic photo, String title) =>
        Navigator.of(context).push<Map<String, dynamic>>(MaterialPageRoute(
          builder: (_) => ObjectRegionPage(
            title: title,
            imageUrl:
                '${_api.baseUrl}/api/demo/evidence/${widget.reservationId}/photos/${photo['id']}',
          ),
        ));
    final first = await select(before, '1/2 · Teslimde eşya alanı');
    if (!mounted || first == null) return;
    final second = await select(after, '2/2 · İadede eşya alanı');
    if (!mounted || second == null) return;
    await _run(() async {
      final result = await _api.compare(widget.reservationId, regions: {
        'beforePhotoId': before['id'],
        'afterPhotoId': after['id'],
        'before': first,
        'after': second,
      });
      if (mounted) setState(() => _comparison = result);
    }, 'Seçilen alanlar karşılaştırıldı; sonucu insan incelemesiyle değerlendirin.');
  }

  String _inconclusiveMessage(String? reason) => switch (reason) {
        'localized_matches' =>
          'Eşyanın yeterli bölümünde eşleşme bulunamadı. Daha net ve benzer açıdan fotoğraflar seçin.',
        'lighting_changed' =>
          'Işık farkı fazla. Benzer ışıkta çekilmiş fotoğraflar kullanın.',
        'large_scene_change' =>
          'Seçilen alanlar çok farklı. Aynı eşyanın aynı yüzünü seçin; büyük değişiklikleri elle inceleyin.',
        _ =>
          'Seçilen alanlar güvenilir biçimde hizalanamadı. Eşyanın aynı yüzünü seçip benzer açıyla tekrar deneyin.',
      };

  @override
  Widget build(BuildContext context) {
    final canUpload =
        !_loading && (_status == 'Approved' || _status == 'Active');
    final canReport =
        !_loading && (_status == 'Active' || _status == 'Completed');
    final photos = (_data?['photos'] as List?) ?? [];
    final reports = (_data?['reports'] as List?) ?? [];
    return Scaffold(
        appBar: AppBar(
            title: const Text('Teslim / iade kayıtları · Demo'),
            actions: [
              IconButton(
                  onPressed: _busy || _loading ? null : _refresh,
                  tooltip: 'Yenile',
                  icon: const Icon(Icons.refresh)),
            ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text(
              'Aynı eşyanın aynı açıdan, benzer ışıkta ve arka planda fotoğraflarını çekin.'),
          if (_status == 'Completed')
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                    'Kiralama tamamlandı. İade fotoğrafları, iade QR kodu okutulmadan önce eklenir.')),
          if (_message != null)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_message!)),
          if (_busy || _loading) const LinearProgressIndicator(),
          if (canUpload) ...[
            Text(
                _status == 'Approved'
                    ? 'Teslim öncesi fotoğrafı'
                    : 'İade öncesi fotoğrafı',
                style: Theme.of(context).textTheme.titleMedium),
            FilledButton.icon(
                onPressed: _busy ? null : () => _photo(ImageSource.camera),
                icon: const Icon(Icons.camera_alt),
                label: const Text('Fotoğraf çek')),
            OutlinedButton(
                onPressed: _busy ? null : () => _photo(ImageSource.gallery),
                child: const Text('Galeriden seç')),
          ],
          Text('Fotoğraf sayısı: ${photos.length}'),
          ...photos.map((p) => ListTile(
              onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => Dialog(
                        child: InteractiveViewer(
                            child: Image.network(
                          '${_api.baseUrl}/api/demo/evidence/${widget.reservationId}/photos/${p['id']}',
                          errorBuilder: (_, error, stack) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Fotoğraf yüklenemedi.')),
                        )),
                      )),
              leading: const Icon(Icons.image),
              title: Text(
                  p['purpose'] == 0 ? 'Teslim fotoğrafı' : 'İade fotoğrafı'),
              subtitle: Text('${p['createdAtUtc']}'))),
          if (canReport) ...[
            TextField(
                controller: _description,
                maxLength: 2000,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Hasar / eksik parça açıklaması')),
            FilledButton(
                onPressed: _busy
                    ? null
                    : () {
                        final text = _description.text.trim();
                        if (text.isEmpty) {
                          setState(() => _message = 'Açıklama yazın.');
                          return;
                        }
                        _run(() async {
                          await _api.reportDamage(widget.reservationId, text);
                          _description.clear();
                        }, 'Bildirim kaydedildi.');
                      },
                child: const Text('Hasar bildirimi kaydet')),
          ],
          ...reports.map((r) => ListTile(
              leading: const Icon(Icons.report_outlined),
              title: Text('${r['description']}'))),
          OutlinedButton(
              onPressed: _busy ||
                      !photos.any((p) => p['purpose'] == 0) ||
                      !photos.any((p) => p['purpose'] == 1)
                  ? null
                  : () => _compare(photos),
              child: const Text('Teslim ve iadeyi karşılaştır')),
          if (_comparison != null) ...[
            Text(_comparison!['status'] == 'inconclusive'
                ? _inconclusiveMessage(_comparison!['reason'] as String?)
                : (_comparison!['boxes'] as List).isEmpty
                    ? 'Seçilen alanda belirgin görsel fark işaretlenmedi. Bu sonuç hasar olmadığını kanıtlamaz.'
                    : 'Seçilen alandaki olası görsel farklılıklar işaretlendi. Bu sonuç kesin hasar kararı değildir.'),
            if (_comparison!['annotatedImageBase64'] != null)
              Image.memory(
                  base64Decode(_comparison!['annotatedImageBase64'] as String)),
          ],
        ]));
  }
}
