import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'reservation_api.dart';
import 'object_region_page.dart';
import 'rental_qr_page.dart';
import 'share_ui.dart';
import 'guided_capture_page.dart';
import 'photo_review_page.dart';
import 'comparison_feedback.dart';

class RentalEvidencePage extends StatefulWidget {
  const RentalEvidencePage(
      {required this.reservationId, required this.status, this.api, super.key});
  final String reservationId;
  final String status;
  final ReservationApi? api;
  @override
  State<RentalEvidencePage> createState() => _RentalEvidencePageState();
}

class _RentalEvidencePageState extends State<RentalEvidencePage> {
  late final _api = widget.api ??
      ReservationApi(
          baseUrl: const String.fromEnvironment('API_BASE_URL',
              defaultValue: 'http://10.0.2.2:5125'));
  final _description = TextEditingController();
  bool _busy = false;
  bool _loading = true;
  String? _status;
  bool _isRenter = true;
  String _title = "Eşya";
  String? _message;
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _comparison;
  bool _messageWarning = false;
  final _resultKey = GlobalKey();
  final _photosKey = GlobalKey();
  final _scrollController = ScrollController();
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _scrollController.dispose();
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
          _isRenter = reservation['isRenter'] as bool? ?? true;
          _title = reservation['itemTitle'] as String? ?? 'Eşya';
          _data = data;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _status = null;
          _messageWarning = true;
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
      _messageWarning = false;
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
        setState(() => _messageWarning = true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _photo(ImageSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      String? path;
      if (source == ImageSource.camera) {
        String? referenceUrl;
        if (_status == 'Active') {
          final delivery = ((_data?['photos'] as List?) ?? [])
              .where((p) => p['purpose'] == 0)
              .toList()
            ..sort((a, b) => DateTime.parse(b['createdAtUtc'])
                .compareTo(DateTime.parse(a['createdAtUtc'])));
          if (delivery.isEmpty) {
            setState(() {
              _busy = false;
              _messageWarning = true;
              _message =
                  'Referans için teslim fotoğrafı bulunamadı. Kayıtları yenile veya galeriden fotoğraf seç.';
            });
            return;
          }
          referenceUrl = _photoUrl(delivery.first);
        }
        path = await Navigator.of(context).push<String>(MaterialPageRoute(
            builder: (_) => GuidedCapturePage(
                referenceUrl: referenceUrl, headers: _api.mediaHeaders)));
      } else {
        path = (await ImagePicker()
                .pickImage(source: source, imageQuality: 85, maxWidth: 2000))
            ?.path;
      }
      if (!mounted) return;
      setState(() => _busy = false);
      if (path == null) return;
      await _run(() async {
        await _api.uploadPhoto(widget.reservationId,
            _status == 'Approved' ? 'Delivery' : 'Return', path!);
        _comparison = null;
      }, 'Fotoğraf kaydedildi.');
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _messageWarning = true;
          _message =
              'Fotoğraf açılamadı. Kamera veya galeri iznini kontrol edin.';
        });
      }
    }
  }

  Future<void> _openQr() async {
    await _refresh();
    if (!mounted || !['Approved', 'Active'].contains(_status)) return;
    final purpose = _status == 'Approved' ? 'Delivery' : 'Return';
    final verified = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => RentalQrPage(
            api: _api, reservationId: widget.reservationId, purpose: purpose)));
    if (mounted) {
      await _refresh();
      if (mounted && verified == true && _status != null) {
        setState(() {
          _messageWarning = false;
          _message = purpose == 'Return'
              ? 'İade doğrulandı. Kiralama tamamlandı.'
              : _status == 'Completed'
                  ? 'Bu kiralama tamamlanmış. Son kayıtlar yüklendi.'
                  : 'Teslim doğrulandı. Kiralama başladı.';
        });
      }
    }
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
            headers: _api.mediaHeaders,
            title: title,
            imageUrl:
                '${_api.baseUrl}/api/evidence/${widget.reservationId}/photos/${photo['id']}',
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
    }, 'Karşılaştırma hazır.');
    if (mounted && _comparison != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _resultKey.currentContext;
        if (mounted && target != null) {
          Scrollable.ensureVisible(target,
              duration: const Duration(milliseconds: 350));
        }
      });
    }
  }

  String _inconclusiveMessage(String? reason) => switch (reason) {
        'insufficient_comparison_area' =>
          'Kenarlar çıkarıldığında karşılaştırılabilecek alan çok küçük kalıyor. Eşyanın çevresinde biraz boşluk bırakarak daha geniş bir alan seç veya fotoğrafları kendin incele.',
        'surface_alignment_uncertain' =>
          'Eşyanın genel şekli eşleşti. Ancak yüzey ayrıntıları, hasar kontrolü yapacak kadar tutarlı hizalanamadı. Bu, seçtiğin alanın küçük olduğu anlamına gelmez. Fotoğrafları büyüterek incele.',
        'lost_surface_detail' =>
          'Fotoğraflardan biri çok parlak veya çok karanlık; yüzey ayrıntıları kaybolmuş. Daha dengeli ışıkta çekilmiş bir fotoğraf kullan.',
        'distributed_differences' =>
          'Farklar eşyanın kenarlarına veya geneline yayılıyor. Sistem ışık ve açı etkisini hasardan güvenilir biçimde ayıramıyor. İki fotoğrafı kendin incele; bu sonuç hasar olmadığı anlamına gelmez.',
        'localized_matches' =>
          'Ayırt edici ayrıntılar logo gibi dar bir yerde toplandığı için bu yöntem tüm yüzeyi doğrulayamadı. Seçtiğin alanı küçültmene veya büyütmene gerek yok; fotoğrafları büyüterek incele.',
        'insufficient_features' ||
        'insufficient_matches' =>
          'Yüzeyde yeterli ayırt edici ayrıntı bulunamadı. Bu, alan seçiminin yanlış olduğu anlamına gelmez. Sistem yerine fotoğrafları büyüterek kontrol et.',
        'lighting_changed' =>
          'Işık farkı fazla. Benzer ışıkta çekilmiş fotoğraflar kullanın.',
        'large_scene_change' =>
          'Fotoğraflar arasındaki fark geniş bir alana yayılıyor. Bu, farklı açı, farklı ürün veya büyük bir değişiklik olabilir; iki fotoğrafı kendin incele.',
        _ =>
          'Seçilen alanlar güvenilir biçimde hizalanamadı. Eşyanın aynı yüzünü seçip benzer açıyla tekrar deneyin.',
      };

  @override
  Widget build(BuildContext context) {
    final canUpload = _isRenter &&
        !_loading &&
        (_status == 'Approved' || _status == 'Active');
    final canReport =
        !_loading && (_status == 'Active' || _status == 'Completed');
    final photos = (_data?['photos'] as List?) ?? [];
    final reports = (_data?['reports'] as List?) ?? [];
    final paired = photos.any((p) => p['purpose'] == 0) &&
        photos.any((p) => p['purpose'] == 1);
    final qrReady = !_busy &&
        !_loading &&
        photos.any((p) => p['purpose'] == (_status == 'Approved' ? 0 : 1));
    return Scaffold(
        appBar: AppBar(title: const Text('Teslim ve iade'), actions: [
          IconButton(
              onPressed: _busy || _loading ? null : _refresh,
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh)),
        ]),
        body: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.all(20),
            children: [
              Row(children: [
                Expanded(
                    child: Text(_title,
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: shareInk))),
                if (_status != null) StatusBadge(_status!),
              ]),
              const SizedBox(height: 6),
              Text('Kiralama #${widget.reservationId.substring(0, 8)}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 20),
              if (_status != null) RentalProgress(_status!),
              const SizedBox(height: 22),
              if (_status == 'Completed')
                const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: InfoPanel(
                        title: 'Kiralama tamamlandı',
                        message:
                            'Teslim ve iade kayıtların burada saklanır. Fotoğrafları inceleyebilir veya karşılaştırabilirsin.')),
              if (_message != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: InfoPanel(
                        message: _message!, warning: _messageWarning)),
              if (_busy || _loading) const LinearProgressIndicator(),
              const SizedBox(height: 12),
              SectionCard(
                  key: _photosKey,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('1. Fotoğraf kayıtları',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        const Text(
                            'Aynı yüzü, benzer açı ve ışıkla çek. Eşyayı tek renk bir zemine koyman karşılaştırmayı kolaylaştırır.',
                            style:
                                TextStyle(color: Colors.black54, height: 1.45)),
                        const SizedBox(height: 16),
                        _photoPreview(photos, 0, 'Teslim fotoğrafı'),
                        if (_status != 'Approved') ...[
                          const SizedBox(height: 12),
                          _photoPreview(photos, 1, 'İade fotoğrafı'),
                        ],
                        if (canUpload) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _photo(ImageSource.camera),
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: Text(_status == 'Approved'
                                  ? 'Teslim fotoğrafı çek'
                                  : 'İade fotoğrafı çek')),
                          TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _photo(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: const Text('Galeriden fotoğraf seç')),
                        ],
                      ])),
              if (_status == 'Active' || _status == 'Completed')
                SectionCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      const Text('2. Görsel kontrol · İsteğe bağlı',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                          paired
                              ? 'İki fotoğrafta da eşyanın tamamını seç. Çok dar bir alan yerine aynı yüzü çerçevele.'
                              : 'Teslim ve iade fotoğrafları eklendiğinde bu adım açılır.',
                          style: const TextStyle(
                              color: Colors.black54, height: 1.45)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                          onPressed: _busy || _loading || !paired
                              ? null
                              : () => _compare(photos),
                          icon: const Icon(Icons.compare_outlined),
                          label:
                              const Text('Eşya alanlarını seç ve karşılaştır')),
                      OutlinedButton.icon(
                          onPressed: _busy || _loading || !paired
                              ? null
                              : () => _reviewPhotos(photos),
                          icon: const Icon(Icons.view_column_outlined),
                          label: const Text('Yan yana incele')),
                    ])),
              if (_comparison != null)
                SectionCard(
                    child: Column(
                        key: _resultKey,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Text(comparisonTitle(_comparison!),
                          style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: shareInk)),
                      const SizedBox(height: 12),
                      if ([
                        'multiscale_log_structure_v1',
                        'multiscale_log_coherence_v2'
                      ].contains(_comparison!['comparisonMethod']))
                        const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                                'Işık etkisi azaltılarak yüzey ayrıntıları karşılaştırıldı.',
                                style: TextStyle(
                                    color: Colors.black54, height: 1.4))),
                      InfoPanel(
                          warning: true,
                          message: _comparison!['status'] == 'inconclusive'
                              ? _inconclusiveMessage(
                                  _comparison!['reason'] as String?)
                              : comparisonReviewNotice(_comparison!)),
                      const SizedBox(height: 12),
                      if (_comparison!['annotatedImageBase64'] != null)
                        ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(base64Decode(
                                _comparison!['annotatedImageBase64']
                                    as String))),
                      TextButton.icon(
                          onPressed: _busy
                              ? null
                              : _comparison!['status'] == 'inconclusive'
                                  ? () => _reviewPhotos(photos)
                                  : () => _compare(photos),
                          icon: Icon(_comparison!['status'] == 'inconclusive'
                              ? Icons.photo_library_outlined
                              : Icons.crop_free),
                          label: Text(_comparison!['status'] == 'inconclusive'
                              ? 'Fotoğrafları incele'
                              : 'Alanları yeniden seç')),
                    ])),
              if (_isRenter && (_status == 'Approved' || _status == 'Active'))
                SectionCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      Text(
                          _status == 'Approved'
                              ? '2. Teslimi doğrula'
                              : '3. İadeyi doğrula',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(
                          qrReady
                              ? 'Kodunu eşya sahibine göster. Eşya sahibi okuttuğunda işlem kaydedilir.'
                              : 'Önce bu aşamanın fotoğrafını ekle. Sonra QR kodunu eşya sahibine göster.',
                          style: const TextStyle(
                              color: Colors.black54, height: 1.45)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                          onPressed: qrReady ? _openQr : null,
                          icon: const Icon(Icons.qr_code_2),
                          label: Text(_status == 'Approved'
                              ? 'Teslim QR kodumu göster'
                              : 'İade QR kodumu göster')),
                    ])),
              SectionCard(
                  child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(top: 12),
                      leading: const Icon(Icons.edit_note, color: sharePrimary),
                      title: const Text('Notlar ve hasar bildirimi'),
                      subtitle: Text('${reports.length} kayıt · İsteğe bağlı'),
                      children: [
                    if (canReport) ...[
                      TextField(
                          controller: _description,
                          maxLength: 2000,
                          maxLines: 3,
                          decoration: const InputDecoration(
                              labelText: 'Gözlemini yaz',
                              hintText:
                                  'Örn. Çizik yok veya sol kenarda çizik var')),
                      FilledButton(
                          onPressed: _busy
                              ? null
                              : () {
                                  final text = _description.text.trim();
                                  if (text.isEmpty) {
                                    setState(() {
                                      _message =
                                          'Kaydetmeden önce açıklama yaz.';
                                      _messageWarning = true;
                                    });
                                    return;
                                  }
                                  _run(() async {
                                    await _api.reportDamage(
                                        widget.reservationId, text);
                                    _description.clear();
                                  }, 'Bildirim kaydedildi.');
                                },
                          child: const Text('Notu kaydet')),
                    ],
                    ...reports.map((r) => ListTile(
                        leading: const Icon(Icons.report_outlined),
                        title: Text('${r['description']}'),
                        subtitle: Text(
                            friendlyDate('${r['createdAtUtc']}', time: true)))),
                    if (reports.isEmpty && !canReport)
                      const Text(
                          'Henüz kayıt yok. Not ekleme, kiralama başladığında açılır.'),
                  ])),
              if (photos.isNotEmpty)
                ExpansionTile(
                    title: Text('Tüm fotoğraflar (${photos.length})'),
                    children: photos
                        .map((p) => ListTile(
                              leading: const Icon(Icons.photo_outlined),
                              onTap: () => _showPhoto(p),
                              title: Text(p['purpose'] == 0
                                  ? 'Teslim fotoğrafı'
                                  : 'İade fotoğrafı'),
                              subtitle: Text(friendlyDate(
                                  '${p['createdAtUtc']}',
                                  time: true)),
                            ))
                        .toList()),
            ]));
  }

  void _reviewPhotos(List<dynamic> photos) {
    final sorted = List<dynamic>.of(photos)
      ..sort((a, b) => DateTime.parse(b['createdAtUtc'])
          .compareTo(DateTime.parse(a['createdAtUtc'])));
    final before = sorted.firstWhere((p) => p['purpose'] == 0);
    final after = sorted.firstWhere((p) => p['purpose'] == 1);
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PhotoReviewPage(
              before:
                  NetworkImage(_photoUrl(before), headers: _api.mediaHeaders),
              after: NetworkImage(_photoUrl(after), headers: _api.mediaHeaders),
              beforeDate: friendlyDate(before['createdAtUtc'], time: true),
              afterDate: friendlyDate(after['createdAtUtc'], time: true),
            )));
  }

  String _photoUrl(dynamic photo) =>
      '${_api.baseUrl}/api/evidence/${widget.reservationId}/photos/${photo['id']}';

  void _showPhoto(dynamic photo) => showDialog<void>(
      context: context,
      builder: (context) => Dialog(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
                child: InteractiveViewer(
                    child: Image.network(_photoUrl(photo),
                        headers: _api.mediaHeaders,
                        errorBuilder: (_, error, stack) => const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Fotoğraf yüklenemedi.'))))),
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Kapat')),
          ])));

  Widget _photoPreview(List<dynamic> photos, int purpose, String title) {
    final matching = photos.where((p) => p['purpose'] == purpose).toList()
      ..sort((a, b) => DateTime.parse(b['createdAtUtc'])
          .compareTo(DateTime.parse(a['createdAtUtc'])));
    final photo = matching.isEmpty ? null : matching.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(title,
                style: const TextStyle(fontWeight: FontWeight.w700))),
        if (photo != null)
          const Icon(Icons.check_circle, color: sharePrimary, size: 18),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: photo == null
              ? Container(
                  height: 90,
                  color: const Color(0xFFF1EFF9),
                  alignment: Alignment.center,
                  child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined,
                            color: Colors.black38),
                        SizedBox(height: 6),
                        Text('Henüz eklenmedi',
                            style:
                                TextStyle(color: Colors.black54, fontSize: 13))
                      ]))
              : Semantics(
                  button: true,
                  label: '$title, büyütmek için dokun',
                  child: InkWell(
                      onTap: () => _showPhoto(photo),
                      child: Image.network(_photoUrl(photo),
                          headers: _api.mediaHeaders,
                          height: 160,
                          fit: BoxFit.cover,
                          errorBuilder: (_, error, stack) => const SizedBox(
                              height: 90,
                              child: Center(
                                  child: Text('Fotoğraf yüklenemedi'))))))),
      if (photo != null)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                '${friendlyDate(photo['createdAtUtc'], time: true)} · Büyütmek için dokun',
                style: const TextStyle(fontSize: 12, color: Colors.black54))),
    ]);
  }
}
