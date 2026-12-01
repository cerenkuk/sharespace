import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'guided_photo.dart';

class GuidedCapturePage extends StatefulWidget {
  const GuidedCapturePage({this.referenceUrl, this.cameraFactory, super.key});
  final String? referenceUrl;
  final Future<CameraController> Function()? cameraFactory;
  @override
  State<GuidedCapturePage> createState() => _GuidedCapturePageState();
}

class _GuidedCapturePageState extends State<GuidedCapturePage>
    with WidgetsBindingObserver {
  CameraController? _camera;
  Future<void>? _release;
  http.Client? _referenceClient;
  Uint8List? _reference;
  double _aspect = 3 / 4;
  double _opacity = .3;
  bool _showReference = true;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _note;
  String? _captured;
  int _epoch = 0;

  bool get _returnPhoto => widget.referenceUrl != null;
  DeviceOrientation get _orientation => _aspect > 1
      ? DeviceOrientation.landscapeLeft
      : DeviceOrientation.portraitUp;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    _epoch++;
    WidgetsBinding.instance.removeObserver(this);
    _referenceClient?.close();
    final camera = _camera;
    if (camera != null) unawaited(camera.dispose());
    unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (state == AppLifecycleState.inactive &&
        camera != null &&
        camera.value.isInitialized) {
      _epoch++;
      _camera = null;
      _busy = false;
      _release = camera.dispose();
      unawaited(_release!);
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed &&
        _camera == null &&
        _captured == null &&
        !_loading) {
      _start();
    }
  }

  Future<void> _start() async {
    final epoch = ++_epoch;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    var referenceStage = false;
    CameraController? camera;
    try {
      await _release;
      if (_returnPhoto && _reference == null) {
        referenceStage = true;
        final client = http.Client();
        _referenceClient = client;
        try {
          final response = await client
              .get(Uri.parse(widget.referenceUrl!))
              .timeout(const Duration(seconds: 20));
          if (response.statusCode != 200 ||
              response.bodyBytes.length > 10 * 1024 * 1024) {
            throw const FormatException();
          }
          final aspect =
              await compute(referencePhotoAspect, response.bodyBytes);
          if (!mounted || epoch != _epoch) return;
          _reference = response.bodyBytes;
          _a…1905 tokens truncated…rence = value)),
              if (_showReference)
                Row(children: [
                  const Icon(Icons.opacity, size: 20),
                  Expanded(
                      child: Slider(
                          value: _opacity,
                          min: .1,
                          max: .6,
                          label: '${(_opacity * 100).round()}%',
                          onChanged: _busy
                              ? null
                              : (value) => setState(() => _opacity = value)))
                ]),
            ],
            if (_note != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_note!, style: const TextStyle(fontSize: 12))),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child:
                      Text(_error!, style: const TextStyle(color: Colors.red))),
            const Text(
                'Şeffaf referans yalnızca rehberdir; kaydedilen fotoğrafa eklenmez.',
                style: TextStyle(fontSize: 11, color: Colors.black54)),
          ]));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(_returnPhoto ? 'İade fotoğrafı' : 'Teslim fotoğrafı')),
        bottomNavigationBar: _loading || (_camera == null && _captured == null)
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (_busy) const LinearProgressIndicator(),
                      Row(children: [
                        Expanded(
                            child: FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : _captured == null
                                        ? _capture
                                        : () =>
                                            Navigator.pop(context, _captured),
                                icon: Icon(_captured == null
                                    ? Icons.camera_alt
                                    : Icons.check),
                                label: Text(_captured == null
                                    ? 'Fotoğraf çek'
                                    : 'Fotoğrafı kullan'))),
                        const SizedBox(width: 8),
                        TextButton(
                            onPressed: _busy
                                ? null
                                : _captured == null
                                    ? _focus
                                    : _retake,
                            child: Text(_captured == null
                                ? 'Netleştir'
                                : 'Yeniden çek')),
                      ]),
                    ]))),
        body: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _camera == null && _captured == null
                    ? Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.no_photography_outlined,
                                      size: 48),
                                  const SizedBox(height: 16),
                                  Text(_error ?? 'Kamera hazır değil.',
                                      textAlign: TextAlign.center),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                      onPressed: _start,
                                      child: const Text('Yeniden dene')),
                                  TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Geri dön')),
                                ])))
                    : LayoutBuilder(builder: (context, constraints) {
                        final frame =
                            ColoredBox(color: Colors.black, child: _frame());
                        if (constraints.maxWidth > constraints.maxHeight) {
                          return Row(children: [
                            Expanded(child: frame),
                            SizedBox(
                                width: 310,
                                child:
                                    SingleChildScrollView(child: _controls()))
                          ]);
                        }
                        return Column(children: [
                          Expanded(child: frame),
                          ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxHeight: constraints.maxHeight * .48),
                              child: SingleChildScrollView(child: _controls()))
                        ]);
                      })),
      );
}
