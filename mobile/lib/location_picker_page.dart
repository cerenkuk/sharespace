import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'services/approximate_location.dart';
import 'design/scrollable_viewport.dart';

Widget mapTiles() => TileLayer(
      urlTemplate: const String.fromEnvironment('MAP_TILE_URL',
          defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'),
      userAgentPackageName: 'com.sharespace.sharespace_mobile.integrationtest',
      maxNativeZoom: 19,
    );

Widget mapAttribution() => ColoredBox(
    color: Colors.white,
    child: TextButton(
        onPressed: () => launchUrl(
            Uri.parse('https://www.openstreetmap.org/copyright'),
            mode: LaunchMode.externalApplication),
        child: const Text('© OpenStreetMap contributors',
            style: TextStyle(fontSize: 11, color: Color(0xff334477)))));

Future<ApproximatePoint?> requestApproximateLocation(
    BuildContext context, ApproximateLocationService service) async {
  final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('Yaklaşık konumunu kullan'),
              content: const Text(
                  'Yakındaki ilanları bulmak için konumun yaklaşık bir bölgeye dönüştürülür. Tam konum kaydedilmez ve arka planda takip edilmez. Harita açılırsa OpenStreetMap harita sağlayıcısına ağ isteği gider.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Vazgeç')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Konumumu kullan'))
              ]));
  if (agreed != true) return null;
  return service.current();
}

class LocationPickerPage extends StatefulWidget {
  const LocationPickerPage(
      {this.initial, this.service, this.renderTiles = true, super.key});
  final ApproximatePoint? initial;
  final ApproximateLocationService? service;
  final bool renderTiles;
  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  final _controller = MapController();
  late ApproximatePoint? _point = widget.initial;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await requestApproximateLocation(
          context, widget.service ?? ApproximateLocationService());
      if (!mounted || p == null) return;
      setState(() => _point = p);
      _controller.move(LatLng(p.latitude, p.longitude), 12);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Yaklaşık bölge seç')),
      body: SafeArea(
          child: ScrollableViewport(
              child: Column(children: [
        Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              const Text(
                  'Haritada bir bölgeye dokun. İşaret yaklaşık bölgeyi gösterir; tam adres paylaşılmaz.'),
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                    onPressed: _busy ? null : _locate,
                    icon: const Icon(Icons.my_location),
                    label: Text(_busy ? 'Konum alınıyor…' : 'Konumumu kullan')),
                FilledButton(
                    onPressed: _point == null || _busy
                        ? null
                        : () => Navigator.pop(context, _point),
                    child: const Text('Bu bölgeyi seç'))
              ]),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ])),
        Expanded(
            child: FlutterMap(
                mapController: _controller,
                options: MapOptions(
                    initialCenter: _point == null
                        ? const LatLng(39, 35)
                        : LatLng(_point!.latitude, _point!.longitude),
                    initialZoom: _point == null ? 5 : 12,
                    minZoom: 3,
                    maxZoom: 14,
                    onTap: (_, p) => setState(() => _point =
                        ApproximatePoint.fromCoordinates(
                            p.latitude, p.longitude))),
                children: [
              if (widget.renderTiles) mapTiles(),
              if (_point != null)
                CircleLayer(circles: [
                  CircleMarker(
                      point: LatLng(_point!.latitude, _point!.longitude),
                      radius: 1600,
                      useRadiusInMeter: true,
                      color: const Color(0x336b64cf),
                      borderColor: const Color(0xff5c62c8),
                      borderStrokeWidth: 2)
                ]),
              Align(alignment: Alignment.bottomRight, child: mapAttribution())
            ])),
      ]))));
}

class LocationField extends StatelessWidget {
  const LocationField(
      {required this.value,
      required this.onChanged,
      this.enabled = true,
      super.key});
  final ApproximatePoint? value;
  final ValueChanged<ApproximatePoint?> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Haritada yaklaşık bölge',
                style: TextStyle(fontWeight: FontWeight.w700)),
            Text(value == null
                ? 'İsteğe bağlı. Yakınımdaki ilanlarda görünmek için bölge seç.'
                : 'Yaklaşık bölge eklendi. Tam adres gösterilmez.'),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: !enabled
                      ? null
                      : () async {
                          final p = await Navigator.push<ApproximatePoint>(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      LocationPickerPage(initial: value)));
                          if (p != null) onChanged(p);
                        },
                  icon: const Icon(Icons.map_outlined),
                  label:
                      Text(value == null ? 'Bölge seç' : 'Bölgeyi değiştir')),
              if (value != null)
                TextButton(
                    onPressed: !enabled ? null : () => onChanged(null),
                    child: const Text('Bölgeyi kaldır'))
            ]),
          ])));
}
