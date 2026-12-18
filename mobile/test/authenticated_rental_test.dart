import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/rental_evidence_page.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/item_detail_page.dart';
import 'package:sharespace_mobile/create_reservation_page.dart';

class OwnerEvidenceApi extends ReservationApi {
  OwnerEvidenceApi() : super(baseUrl: 'http://test');
  @override
  Future<Map<String, dynamic>> getReservation(String id) async =>
      {'status': 'Approved', 'isRenter': false, 'itemTitle': 'Gerçek ilan'};
  @override
  Future<Map<String, dynamic>> evidence(String id) async =>
      {'photos': [], 'reports': []};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() =>
      SharedPreferences.setMockInitialValues({'token': 'real-session-token'}));

  testWidgets('owner sees real item title and cannot display renter QR',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: RentalEvidencePage(
            reservationId: '00000000-0000-0000-0000-000000000001',
            status: 'Approved',
            api: OwnerEvidenceApi())));
    await tester.pumpAndSettle();
    expect(find.text('Gerçek ilan'), findsOneWidget);
    expect(find.text('Teslim QR kodumu göster'), findsNothing);
    expect(find.text('İade QR kodumu göster'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rent button opens the real listing reservation form',
      (tester) async {
    final api = ItemApi(
        baseUrl: 'http://test',
        client: MockClient((request) async => http.Response(
            jsonEncode({
              'id': 'real-item',
              'ownerId': 'owner',
              'categoryId': 'category',
              'categoryName': 'Kamp',
              'title': 'Kullanıcının çadırı',
              'description': 'Ekipman',
              'dailyPrice': 125.5,
              'depositAmount': 400,
              'condition': 'İyi',
              'city': 'Ankara',
              'district': 'Merkez',
              'images': [],
              'unavailableRanges': [],
              'canReserve': true,
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'})));
    await tester.pumpWidget(
        MaterialApp(home: ItemDetailPage(itemId: 'real-item', api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Kirala ('));
    await tester.pumpAndSettle();
    expect(find.byType(CreateReservationPage), findsOneWidget);
    final page = tester
        .widget<CreateReservationPage>(find.byType(CreateReservationPage));
    expect(page.itemId, 'real-item');
    expect(page.itemName, 'Kullanıcının çadırı');
    expect(page.api?.baseUrl, 'http://test');
    expect(tester.takeException(), isNull);
  });
}
