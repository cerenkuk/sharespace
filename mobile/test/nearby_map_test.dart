import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/nearby_items_map.dart';
import 'package:sharespace_mobile/item_explore_page.dart';
import 'package:sharespace_mobile/services/approximate_location.dart';

http.Response response(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});
Map<String, dynamic> listing(String id,
        {double? latitude = 39.91, double? longitude = 41.27}) =>
    {
      'id': id,
      'ownerId': 'owner',
      'categoryId': 'category',
      'categoryName': 'Elektronik',
      'title': 'Test $id',
      'description': 'Örnek',
      'dailyPrice': 100,
      'depositAmount': 50,
      'condition': 'İyi',
      'city': 'Erzurum',
      'district': 'Yakutiye',
      'latitude': latitude,
      'longitude': longitude,
      'isAvailable': true
    };

class FakeLocation extends ApproximateLocationService {
  FakeLocation({this.denied = false});
  final bool denied;
  int calls = 0;
  @override
  Future<ApproximatePoint> current() async {
    calls++;
    if (denied) {
      throw Exception('Konum izni verilmedi. Listeyi kullanabilirsin.');
    }
    return ApproximatePoint.fromCoordinates(39.904213, 41.273911);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  test('only coarse region and filters leave the device in nearby search',
      () async {
    final api = ItemApi(client: MockClient((r) async {
      expect(r.url.queryParameters['latitude'], '39.91');
      expect(r.url.queryParameters['longitude'], '41.27');
      expect(r.url.queryParameters['radiusKm'], '25.0');
      expect(r.url.queryParameters['city'], 'Erzurum');
      expect(r.url.queryParameters['maxPrice'], '200.0');
      return response([]);
    }));
    await api.nearbyItems(
        point: const ApproximatePoint(39.904213, 41.273911),
        radiusKm: 25,
        city: 'Erzurum',
        maxPrice: 200);
  });
  testWidgets(
      'map/list toggle groups shared regions and never prompts for location on open',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final location = FakeLocation();
    final api = ItemApi(
        client: MockClient((r) async => response(
            r.url.path.endsWith('categories')
                ? []
                : [
                    listing('one'),
                    listing('two'),
                    listing('none', latitude: null, longitude: null)
                  ])));
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.5)),
            child: child!),
        home: ItemExplorePage(
            api: api, locationService: location, renderMapTiles: false)));
    await tester.pumpAndSettle();
    expect(location.calls, 0);
    expect(find.byType(FlutterMap), findsNothing);
    await tester.tap(find.text('Harita'));
    await tester.pumpAndSettle();
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('2 ilan'), findsOneWidget);
    expect(find.textContaining('1 ilanda bölge ekli değil'), findsOneWidget);
    await tester.tap(find.text('2 ilan'));
    await tester.pumpAndSettle();
    expect(find.text('Test one'), findsOneWidget);
    final selectedList = find
        .descendant(
            of: find.byType(NearbyItemsMap), matching: find.byType(ListView))
        .first;
    await tester.ensureVisible(selectedList);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Test two'), 120,
        scrollable: find
            .descendant(of: selectedList, matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    expect(find.text('Test two'), findsOneWidget);
    await tester.ensureVisible(find.text('Liste'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liste'));
    await tester.pumpAndSettle();
    expect(find.byType(FlutterMap), findsNothing);
    expect(location.calls, 0);
    expect(tester.takeException(), isNull);
  });
  for (final denied in [false, true]) {
    testWidgets(
        'explicit nearby request handles denied=$denied and can return to ordinary search',
        (tester) async {
      final queries = <Map<String, String>>[];
      final location = FakeLocation(denied: denied);
      final api = ItemApi(client: MockClient((r) async {
        if (!r.url.path.endsWith('categories')) {
          queries.add(r.url.queryParameters);
        }
        return response([]);
      }));
      await tester.pumpWidget(MaterialApp(
          home: ItemExplorePage(api: api, locationService: location)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yakınımdaki ilanlar'));
      await tester.pumpAndSettle();
      expect(location.calls, 0);
      await tester.tap(find.text('Konumumu kullan'));
      await tester.pumpAndSettle();
      expect(location.calls, 1);
      if (denied) {
        expect(find.textContaining('Konum izni verilmedi'), findsOneWidget);
        expect(queries.last.containsKey('latitude'), isFalse);
      } else {
        expect(queries.last['latitude'], '39.91');
        await tester.tap(find.text('Konumu temizle'));
        await tester.pumpAndSettle();
        expect(queries.last.containsKey('latitude'), isFalse);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
