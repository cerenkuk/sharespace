import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/reservation_list_page.dart';

class ListApi extends ReservationApi {
  ListApi() : super(baseUrl: 'http://test');
  String status = 'Approved';
  int calls = 0;
  @override
  Future<List<Map<String, dynamic>>> list(String renterId) async {
    calls++;
    return [
      {
        'id': '00000000-0000-0000-0000-000000000001',
        'status': status,
        'startDate': '2026-12-21',
        'endDate': '2026-12-26'
      }
    ];
  }
}

void main() {
  testWidgets(
      'renter list refresh replaces the Future without returning it from setState',
      (tester) async {
    final api = ListApi();
    await tester.pumpWidget(MaterialApp(home: ReservationListPage(api: api)));
    await tester.pumpAndSettle();
    api.status = 'Active';
    await tester.tap(find.byTooltip('Yenile'));
    await tester.pumpAndSettle();
    expect(api.calls, 2);
    expect(find.text('Kiralama sürüyor'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
