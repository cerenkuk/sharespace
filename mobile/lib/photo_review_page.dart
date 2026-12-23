import 'package:flutter/material.dart';
import 'design/scrollable_viewport.dart';

/// Independent viewports: matching screen coordinates do not imply alignment.
class PhotoReviewPage extends StatefulWidget {
  const PhotoReviewPage(
      {required this.before,
      required this.after,
      required this.beforeDate,
      required this.afterDate,
      super.key});
  final ImageProvider before;
  final ImageProvider after;
  final String beforeDate;
  final String afterDate;

  @override
  State<PhotoReviewPage> createState() => _PhotoReviewPageState();
}

class _PhotoReviewPageState extends State<PhotoReviewPage> {
  final _before = TransformationController();
  final _after = TransformationController();
  bool _stacked = false;

  @override
  void dispose() {
    _before.dispose();
    _after.dispose();
    super.dispose();
  }

  void _reset() {
    _before.value = Matrix4.identity();
    _after.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Fotoğrafları incele')),
        body: SafeArea(
            child: ScrollableViewport(
                child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                  '+ düğmesiyle veya çift dokunarak büyüt. Sürükleyerek ayrıntılara bak. '
                  'Fotoğraflar ayrı hareket eder; otomatik hizalama uygulanmaz.',
                  style: Theme.of(context).textTheme.bodySmall)),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child:
                  Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
                TextButton.icon(
                    onPressed: () => setState(() {
                          _stacked = !_stacked;
                          _reset();
                        }),
                    icon: Icon(_stacked
                        ? Icons.view_column_outlined
                        : Icons.table_rows_outlined),
                    label:
                        Text(_stacked ? 'Yan yana göster' : 'Alt alta göster')),
                TextButton.icon(
                    onPressed: _reset,
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Görünümü sıfırla')),
              ])),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Flex(
                      direction: _stacked ? Axis.vertical : Axis.horizontal,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            child: _PhotoPane(
                                title: 'Teslim',
                                date: widget.beforeDate,
                                image: widget.before,
                                controller: _before)),
                        const SizedBox(width: 8, height: 8),
                        Expanded(
                            child: _PhotoPane(
                                title: 'İade',
                                date: widget.afterDate,
                                image: widget.after,
                                controller: _after)),
                      ]))),
        ]))),
      );
}

class _PhotoPane extends StatefulWidget {
  const _PhotoPane(
      {required this.title,
      required this.date,
      required this.image,
      required this.controller});
  final String title;
  final String date;
  final ImageProvider image;
  final TransformationController controller;
  @override
  State<_PhotoPane> createState() => _PhotoPaneState();
}

class _PhotoPaneState extends State<_PhotoPane> {
  int _attempt = 0;
  Size _viewport = Size.zero;

  void _zoomTo(double requested) {
    final scale = requested.clamp(1.0, 8.0);
    if (scale == 1 || _viewport.isEmpty) {
      widget.controller.value = Matrix4.identity();
      return;
    }
    final center = Offset(_viewport.width / 2, _viewport.height / 2);
    final scene = widget.controller.toScene(center);
    final dx = (center.dx - scene.dx * scale)
        .clamp(_viewport.width * (1 - scale), 0.0);
    final dy = (center.dy - scene.dy * scale)
        .clamp(_viewport.height * (1 - scale), 0.0);
    widget.controller.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(dx, dy, 0);
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(widget.date,
                        style: Theme.of(context).textTheme.labelSmall),
                  ])),
          ValueListenableBuilder<Matrix4>(
              valueListenable: widget.controller,
              builder: (context, matrix, child) {
                final scale = matrix.getMaxScaleOnAxis();
                return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                          tooltip: '${widget.title} fotoğrafını küçült',
                          visualDensity: VisualDensity.compact,
                          onPressed:
                              scale <= 1 ? null : () => _zoomTo(scale / 1.5),
                          icon: const Icon(Icons.remove_circle_outline)),
                      Flexible(
                          child: Text('${scale.toStringAsFixed(1)}×',
                              style: Theme.of(context).textTheme.labelSmall)),
                      IconButton(
                          tooltip: '${widget.title} fotoğrafını büyüt',
                          visualDensity: VisualDensity.compact,
                          onPressed:
                              scale >= 8 ? null : () => _zoomTo(scale * 1.5),
                          icon: const Icon(Icons.add_circle_outline)),
                    ]);
              }),
          Expanded(child: LayoutBuilder(builder: (context, constraints) {
            _viewport = constraints.biggest;
            return ClipRect(
                child: GestureDetector(
                    onDoubleTap: () => _zoomTo(
                        widget.controller.value.getMaxScaleOnAxis() > 1
                            ? 1
                            : 2.5),
                    child: InteractiveViewer(
                        transformationController: widget.controller,
                        minScale: 1,
                        maxScale: 8,
                        child: SizedBox.expand(
                            child: Image(
                          key: ValueKey(_attempt),
                          image: widget.image,
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, progress) =>
                              progress == null
                                  ? child
                                  : const Center(
                                      child: CircularProgressIndicator()),
                          errorBuilder: (context, error, stack) => Center(
                              child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text('Fotoğraf yüklenemedi.',
                                            textAlign: TextAlign.center),
                                        TextButton(
                                            onPressed: () async {
                                              await widget.image.evict();
                                              if (mounted) {
                                                setState(() => _attempt++);
                                              }
                                            },
                                            child: const Text('Yeniden dene'))
                                      ]))),
                        )))));
          })),
        ]),
      );
}
