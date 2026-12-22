import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sharespace_mobile/create_item_page.dart';
import 'package:sharespace_mobile/design/space_design.dart';
import 'package:sharespace_mobile/item_api.dart';

void main() {
  testWidgets(
      'listing form fits narrow phone with larger text and separate pricing action',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = ItemApi(
        client: MockClient((_) async => http.Response(
            jsonEncode([
              {
                'id': 'c',
                'name': 'Elektronik & Projeksiyon',
                'slug': 'elektronik'
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'})));
    await tester.pumpWidget(MaterialApp(
        theme: spaceTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!),
        home: CreateItemPage(api: api)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final price = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Günlük ücret (₺)');
    await tester.ensureVisible(price);
    await tester.pumpAndSettle();
    final position = Scrollable.of(tester.element(price)).position;
    final priceBottom = tester.getRect(price).bottom + position.pixels;
    await tester.ensureVisible(find.text('Akıllı fiyat önerisi al'));
    await tester.pumpAndSettle();
    expect(
        priceBottom,
        lessThanOrEqualTo(
            tester.getRect(find.text('Akıllı fiyat önerisi al')).top +
                position.pixels));
    expect(tester.takeException(), isNull);
  });
}
