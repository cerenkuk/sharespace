import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'item_api.dart';
import 'location_picker_page.dart';
import 'services/approximate_location.dart';

class NearbyItemsMap extends StatefulWidget {
  const NearbyItemsMap(
      {required this.items,
      required this.onOpen,
      this.origin,
      this.imageUrl,
      this.renderTiles = true,
      super.key});
  final List<ItemSummaryModel> items;
  final ValueChanged<ItemSummaryModel> onOpen;
  final ApproximatePoint? origin;
  final String Function(String?)? imageUrl;
  final bool renderTiles;
  @override
  State<NearbyItemsMap> createState() => _NearbyItemsMapState();
}

class _NearbyItemsMapState extends State<NearbyItemsMap> {
  String? _selected;
  @override
  Widget build(BuildContext context) {
    final groups = <String, List<ItemSummaryModel>>{};
    for (final item in widget.items) {
      final point = item.mapPoint;
      if (point != null) {
        (groups['${point.latitude},${point.longitude}'] ??= []).add(item);
      }
    }
    final points = groups.values
        .map((g) =>
            LatLng(g.first.mapPoint!.latitude, g.first.mapPoint!.longitude))
        .toList();
    final selected = groups[_selected] ?? const <ItemSummaryModel>[];
    final missing = widget.items.length -
        groups.values.fold<int>(0, (sum, g) => sum + g.length);
    return Column(children: [
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Text(
              'Yaklaşık bölgeler gösterilir; tam adres paylaşılmaz.${missing == 0 ? '' : ' $missing ilanda bölge ekli değil; listede görebilirsin.'}',
              style: Theme.of(context).textTheme.bodySmall)),
      Expanded(
          child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: FlutterMap(
                  key: ValueKey(
                      '${groups.keys.join(';')}/${widget.origin?.latitude}/${widget.origin?.longitude}'),
                  options: MapOptions(
                      initialCenter: widget.origin != null
                          ? LatLng(
                              widget.origin!.latitude, widget.origin!.longitude)
                          : points.firstOrNull ?? const LatLng(39, 35),
                      initialZoom:
                          widget.origin != null || points.length == 1 ? 11 : 5,
                      initialCameraFit:
                          widget.origin == null && points.length > 1
                              ? CameraFit.bounds(
                                  bounds: LatLngBounds.fromPoints(points),
                                  padding: const EdgeInsets.all(45),
                                  maxZoom: 12)
                              : null,
                      minZoom: 3,
                      maxZoom: 14),
                  children: [
                    if (widget.renderTiles) mapTiles(),
                    CircleLayer(circles: [
                      for (final p in points)
                        CircleMarker(
                            point: p,
                            radius: 1600,
                            useRadiusInMeter: true,
                            color: const Color(0x225a65cf))
                    ]),
                    MarkerLayer(markers: [
                      for (final group in groups.entries)
                        Marker(
                            point: LatLng(group.value.first.mapPoint!.latitude,
                                group.value.first.mapPoint!.longitude),
                            width: 112,
                            height: 58,
                            child: Center(
                                child: FilledButton(
                                    onPressed: () =>
                                        setState(() => _selected = group.key),
                                    style: FilledButton.styleFrom(
                                        backgroundColor: _selected == group.key
                                            ? const Color(0xff8652bc)
                                            : const Color(0xff496acb),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10)),
                                    child: Text(
                                        group.value.length > 1
                                            ? '${group.value.length} ilan'
                                            : '${group.value.first.dailyPrice.toStringAsFixed(0)} ₺',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis))))
                    ]),
                    Align(
                        alignment: Alignment.bottomRight,
                        child: mapAttribution()),
                  ]))),
      if (points.isEmpty)
        const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
                'Bu sonuçlarda harita bölgesi eklenmiş ilan yok. Listeyi kullanabilir veya filtreyi genişletebilirsin.')),
      AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: selected.isEmpty
              ? const SizedBox.shrink()
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      children: [
                        for (final item in selected)
                          Card(
                              child: ListTile(
                                  onTap: () => widget.onOpen(item),
                                  leading: item.primaryImageUrl == null ||
                                          widget.imageUrl == null
                                      ? const Icon(Icons.inventory_2_outlined)
                                      : ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Image.network(
                                              widget.imageUrl!(
                                                  item.primaryImageUrl),
                                              width: 44,
                                              height: 44,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => const Icon(
                                                  Icons.inventory_2_outlined))),
                                  title: Text(item.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                  subtitle:
                                      Text('${item.city} / ${item.district}\n${item.dailyPrice.toStringAsFixed(0)} ₺/gün${item.distanceKm == null ? '' : ' · Yaklaşık ${item.distanceKm} km'}'),
                                  trailing: const Icon(Icons.chevron_right))),
                      ]))),
    ]);
  }
}
