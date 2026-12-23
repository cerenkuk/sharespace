import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/item_explore_page.dart';
import 'package:sharespace_mobile/my_items_page.dart';

Map<String, dynamic> item({bool active = true}) => {
      'id': 'item-1',
      'ownerId': 'real-user',
      'categoryId': 'category',
      'categoryName': 'Kamp',
      'title': 'Test Çadırı',
      'description': 'Ekipman',
      'dailyPrice': 125.50,
      'depositAmount': 300,
      'condition': 'İyi',
      'city': 'Ankara',
      'district': 'Çankaya',
      'isAvailable': true,
      'isActive': active,
      'images': [],
      'unavailableRanges': []
    };
void main() {
  setUp(() =>
      SharedPreferences.setMockInitialValues({'token': 'signed-in-token'}));
  test('create uses session bearer and never submits a demo owner', () async {
    final api = ItemApi(
        baseUrl: 'https://test',
        client: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer signed-in-token');
          expect(request.url.path, '/api/items');
          expect(jsonDecode(request.body).containsKey('ownerId'), isFalse);
          return http.Response(jsonEncode(item()), 201,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));
    final result = await api.createItem(
        categoryId: 'category',
        title: 'Test Çadırı',
        description: 'Ekipman',
        dailyPrice: 125.50,
        depositAmount: 300,
        condition: 'İyi',
        city: 'Ankara',
        district: 'Çankaya');
    expect(result.ownerId, 'real-user');
  });
  test('mine, update and delete authenticate with the stored session',
      () async {
    final requests = <http.Request>[];
    final api = ItemApi(
        baseUrl: 'https://test',
        client: MockClient((request) async {
          requests.add(request);
          expect(request.headers['Authorization'], 'Bearer signed-in-token');
          if (request.method == 'GET') {
            return http.Response(jsonEncode([item(active: false)]), 200,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }
          if (request.method == 'DELETE') return http.Response('', 204);
          expect(jsonDecode(request.body).containsKey('ownerId'), isFalse);
          return http.Response(jsonEncode(item()), 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));
    expect((await api.myItems()).single.isActive, isFalse);
    expect(requests.first.url.path, '/api/items/mine');
    await api.updateItem(
        id: 'item-1',
        categoryId: 'category',
        title: 'Edited',
        description: '',
        dailyPrice: 150,
        depositAmount: 300,
        condition: 'İyi',
        city: 'Ankara',
        district: 'Çankaya',
        isActive: true);
    await api.deleteItem('item-1');
    expect(requests.map((x) => x.method), ['GET', 'PUT', 'DELETE']);
  });
  test('search preserves fractional price and date filters', () async {
    final api = ItemApi(
        baseUrl: 'https://test',
        client: MockClient((request) async {
          final q = request.url.queryParameters;
          expect(q['keyword'], 'çadır');
          expect(q['minPrice'], '125.5');
          expect(q['maxPrice'], '200.75');
          expect(q['startDate'], '2027-01-12');
          expect(q['endDate'], '2027-01-14');
          expect(q['categoryId'], 'category');
          expect(q['city'], 'Ankara');
          expect(q['sortBy'], 'price_asc');
          return http.Response('[]', 200);
        }));
    await api.searchItems(
        keyword: ' çadır ',
        minPrice: 125.5,
        maxPrice: 200.75,
        categoryId: 'category',
        city: 'Ankara',
        startDate: DateTime(2027, 1, 12),
        endDate: DateTime(2027, 1, 14),
        sortBy: 'price_asc');
  });
  testWidgets('my listings keeps inactive server-owned items visible',
      (tester) async {
    final paths = <String>[];
    final api = ItemApi(
        baseUrl: 'https://test',
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('categories')) {
            return http.Response('[]', 200);
          }
          return http.Response(jsonEncode([item(active: false)]), 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));
    await tester.pumpWidget(MaterialApp(home: MyItemsPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Test Çadırı'), findsOneWidget);
    expect(paths, contains('/api/items/mine'));
    expect(paths, isNot(contains('/api/items')));
    expect(tester.takeException(), isNull);
  });
  testWidgets('explore submits typed keyword to search', (tester) async {
    String? keyword;
    final api = ItemApi(
        baseUrl: 'https://test',
        client: MockClient((request) async {
          if (request.url.path.endsWith('categories')) {
            return http.Response('[]', 200);
          }
          keyword = request.url.queryParameters['keyword'];
          return http.Response('[]', 200);
        }));
    await tester.pumpWidget(MaterialApp(home: ItemExplorePage(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'çadır');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(keyword, 'çadır');
    expect(tester.takeException(), isNull);
  });
}
