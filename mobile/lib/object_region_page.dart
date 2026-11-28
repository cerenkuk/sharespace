import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Coordinates always refer to the displayed image, excluding letterboxing.
class ObjectRegionPage extends StatefulWidget {
  const ObjectRegionPage(
      {required this.imageUrl, required this.title, super.key});
  final String imageUrl;
  final String title;
  @override
  State<ObjectRegionPage> createState() => _ObjectRegionPageState();
}

class _ObjectRegionPageState extends State<ObjectRegionPage> {
  Uint8List? _bytes;
  double _ratio = 1;
  int _width = 0, _height = 0;
  Rect? _region;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    final client = http.Client();
    try {
      final response = await client
          .get(Uri.parse(widget.imageUrl))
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
      client.close();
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
          child: Column(children: [
        const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Parmağınızla eşyanın çevresine bir dikdörtgen çizin. '
                'Eşyanın tamamını alın; el ve arka planı mümkün olduğunca dışarıda bırakın.')),
        Expanded(
            child: _bytes == null
                ? Center(
                    child: _error == null
                        ? const CircularProgressIndicator()
                        : TextButton(onPressed: _load, child: Text(_error!)))
                : Center(
                    child: AspectRatio(
                        aspectRatio: _ratio,
                        child: RegionSelectionCanvas(
                          onChanged: (value) => setState(() => _region = value),
                          child: Image.memory(_bytes!, fit: BoxFit.fill),
                        )))),
        Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text(valid
                  ? 'Seçilen alan karşılaştırılacak.'
                  : 'Eşyanın bulunduğu alanı seçin (en az 64 × 64 piksel).'),
              FilledButton(
                  onPressed: valid
                      ? () => Navigator.pop(context, {
                            'x': _region!.left,
                            'y': _region!.top,
                            'width': _region!.width,
                            'height': _region!.height,
                          })
                      : null,
                  child: const Text('Bu alanı kullan')),
            ])),
      ])),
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
              Positioned(
                left: _region!.left * constraints.maxWidth,
                top: _region!.top * constraints.maxHeight,
                width: _region!.width * constraints.maxWidth,
                height: _region!.height * constraints.maxHeight,
                child: IgnorePointer(
                    child: Container(
                        decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.12),
                  border: Border.all(color: Colors.blue, width: 3),
                ))),
              ),
          ]),
        );
      });
}
