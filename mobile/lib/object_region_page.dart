import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'design/scrollable_viewport.dart';
import 'package:http/http.dart' as http;
import 'share_ui.dart';

/// Coordinates always refer to the displayed image, excluding letterboxing.
class ObjectRegionPage extends StatefulWidget {
  const ObjectRegionPage(
      {required this.imageUrl,
      required this.title,
      this.client,
      this.headers = const {},
      super.key});
  final Map<String, String> headers;
  final String imageUrl;
  final String title;
  final http.Client? client;
  @override
  State<ObjectRegionPage> createState() => _ObjectRegionPageState();
}

class _ObjectRegionPageState extends State<ObjectRegionPage> {
  Uint8List? _bytes;
  double _ratio = 1;
  int _width = 0, _height = 0;
  Rect? _region;
  int _selectionVersion = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final client = widget.client ?? http.Client();
    try {
      final response = await client
          .get(Uri.parse(widget.imageUrl), headers: widget.headers)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw const FormatException();
      final codec = await ui.instantiateImageCodec(response.bodyBytes);
      try {
        final frame = await codec.getNextFrame();
        _width = frame.image.width;
        _height = frame.image.height;
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) {
        setState(() {
          _bytes = response.bodyBytes;
          _ratio = _width / _height;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
            () => _error = 'Fotoğraf yüklenemedi. Bağlantıyı kontrol edin.');
      }
    } finally {
      if (widget.client == null) client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final serviceScale =
        math.min(1.0, 1200 / math.max(1, math.max(_width, _height)));
    final valid = _region != null &&
        _region!.width * _width * serviceScale >= 64 &&
        _region!.height * _height * serviceScale >= 64;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
          child: ScrollableViewport(
              minHeight: 740,
              child: Column(children: [
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: InfoPanel(
                        title: 'Eşyanın tamamını çerçevele',
                        message:
                            'Parmağını bir köşeden diğerine sürükle. Çok dar seçme; eşyanın aynı yüzü iki fotoğrafta da görünmeli.')),
                Expanded(
                    child: _bytes == null
                        ? Center(
                            child: _error == null
                                ? const CircularProgressIndicator()
                                : TextButton(
                                    onPressed: _load, child: Text(_error!)))
                        : Center(
                            child: AspectRatio(
                                aspectRatio: _ratio,
                                child: RegionSelectionCanvas(
                                  key: ValueKey(_selectionVersion),
                                  onChanged: (value) =>
                                      setState(() => _region = value),
                                  child:
                                      Image.memory(_bytes!, fit: BoxFit.fill),
                                )))),
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      Text(valid
                          ? 'Çerçeve hazır. İstersen tekrar çizerek değiştirebilirsin.'
                          : _region == null
                              ? 'Başlamak için fotoğrafın üzerinde sürükle.'
                              : 'Alan çok küçük. Eşyanın tamamını içine al.'),
                      TextButton(
                          onPressed: _region == null
                              ? null
                              : () => setState(() {
                                    _region = null;
                                    _selectionVersion++;
                                  }),
                          child: const Text('Seçimi temizle')),
                      SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                              onPressed: valid
                                  ? () => Navigator.pop(context, {
                                        'x': _region!.left,
                                        'y': _region!.top,
                                        'width': _region!.width,
                                        'height': _region!.height,
                                      })
                                  : null,
                              icon: const Icon(Icons.check),
                              label: const Text('Bu alanla devam et'))),
                    ])),
              ]))),
    );
  }
}

class RegionSelectionCanvas extends StatefulWidget {
  const RegionSelectionCanvas(
      {required this.child, required this.onChanged, super.key});
  final Widget child;
  final ValueChanged<Rect> onChanged;
  @override
  State<RegionSelectionCanvas> createState() => _RegionSelectionCanvasState();
}

class _RegionSelectionCanvasState extends State<RegionSelectionCanvas> {
  Offset? _start;
  Rect? _region;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        Offset normalize(Offset point) => Offset(
              (point.dx / constraints.maxWidth).clamp(0.0, 1.0),
              (point.dy / constraints.maxHeight).clamp(0.0, 1.0),
            );
        void update(Offset point) {
          final region = Rect.fromPoints(_start!, normalize(point));
          setState(() => _region = region);
          widget.onChanged(region);
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (details) {
            _start = normalize(details.localPosition);
            update(details.localPosition);
          },
          onPanUpdate: (details) => update(details.localPosition),
          child: Stack(fit: StackFit.expand, children: [
            widget.child,
            if (_region != null)
              Positioned.fill(
                  child: IgnorePointer(
                      child: CustomPaint(
                          painter: _SelectionShadePainter(_region!)))),
            if (_region != null)
              Positioned(
                left: _region!.left * constraints.maxWidth,
                top: _region!.top * constraints.maxHeight,
                width: _region!.width * constraints.maxWidth,
                height: _region!.height * constraints.maxHeight,
                child: IgnorePointer(
                    child: Container(
                        decoration: BoxDecoration(
                  border: Border.all(color: sharePrimary, width: 3),
                ))),
              ),
          ]),
        );
      });
}

class _SelectionShadePainter extends CustomPainter {
  const _SelectionShadePainter(this.region);
  final Rect region;
  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromLTWH(
        region.left * size.width,
        region.top * size.height,
        region.width * size.width,
        region.height * size.height);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(hole);
    canvas.drawPath(
        path, Paint()..color = Colors.black.withValues(alpha: 0.45));
  }

  @override
  bool shouldRepaint(_SelectionShadePainter oldDelegate) =>
      oldDelegate.region != region;
}
