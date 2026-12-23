import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/reservation_list_page.dart';
import 'package:sharespace_mobile/test_payment_page.dart';
import 'package:sharespace_mobile/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ListApi extends ReservationApi {
  ListApi() : super(baseUrl: 'http://test');
  String status = 'Approved';
  int calls = 0;
  @override
  Future<List<Map<String, dynamic>>> list() async {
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
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  testWidgets(
      'rental card opens payment for the selected rental with the current session',
      (tester) async {
    final api = ListApi();
    final session = ApiClient(baseUrl: 'https://test.invalid/api');
    await tester.pumpWidget(
        MaterialApp(home: ReservationListPage(api: api, session: session)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(
        const ValueKey('rental-payment-00000000-0000-0000-0000-000000000001')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final page = tester.widget<TestPaymentPage>(find.byType(TestPaymentPage));
    expect(page.reservationId, '00000000-0000-0000-0000-000000000001');
    expect(identical(page.session, session), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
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
