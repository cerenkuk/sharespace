import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/incoming_requests_page.dart';
import 'package:sharespace_mobile/reservation_api.dart';

const ownerRental = '00000000-0000-0000-0000-000000000001';

class OwnerApi extends ReservationApi {
  OwnerApi(this.status) : super(baseUrl: 'http://test');
  String status;
  bool failStatus = false, failIncoming = false;
  @override
  Future<Map<String, dynamic>> getReservation(String id) async {
    if (failStatus) throw const SocketException('status unavailable');
    return {'id': ownerRental, 'status': status};
  }

  @override
  Future<List<Map<String, dynamic>>> incoming() async {
    if (failIncoming) throw const SocketException('list unavailable');
    return [
      {
        'id': ownerRental,
        'status': status,
        'startDate': '2026-12-21',
        'endDate': '2026-12-26'
      }
    ];
  }
}

Future<void> openOwner(WidgetTester tester, OwnerApi api,
    Future<bool?> Function(BuildContext, String, String) verify) async {
  await tester.pumpWidget(
      MaterialApp(home: IncomingRequestsPage(api: api, verifyQr: verify)));
  await tester.pumpAndSettle();
}

Future<void> tapOwner(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title));
  await tester.pumpAndSettle();
  await tester.tap(find.text(title));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'owner refresh displays new status without a Future-returning setState',
      (tester) async {
    final api = OwnerApi('Approved');
    await openOwner(tester, api, (_, id, purpose) async => null);
    api.status = 'Active';
    await tester.tap(find.byTooltip('Yenile'));
    await tester.pumpAndSettle();
    expect(find.text('İade kodunu okut'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final delivery in [true, false]) {
    testWidgets(
        'owner reconciles committed ${delivery ? 'delivery' : 'return'} after an exception',
        (tester) async {
      final api = OwnerApi(delivery ? 'Approved' : 'Active');
      var calls = 0;
      await openOwner(tester, api, (_, id, purpose) async {
        calls++;
        api.status = delivery ? 'Active' : 'Completed';
        throw const SocketException('lost after commit');
      });
      await tapOwner(
          tester, delivery ? 'Teslim kodunu okut' : 'İade kodunu okut');
      expect(
          find.text(
              delivery ? 'Teslim kaydı doğrulandı.' : 'İade kaydı doğrulandı.'),
          findsOneWidget);
      expect(find.text('Bağlantı kurulamadı. Tekrar deneyin.'), findsNothing);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
      'list refresh reconciles unknown verification even if status endpoint remains unavailable',
      (tester) async {
    final api = OwnerApi('Approved');
    var calls = 0;
    await openOwner(tester, api, (_, id, purpose) async {
      calls++;
      api.status = 'Active';
      api.failStatus = true;
      api.failIncoming = true;
      throw const SocketException('lost after commit');
    });
    await tapOwner(tester, 'Teslim kodunu okut');
    expect(
        find.textContaining('Doğrulamanın sonucu alınamadı'), findsOneWidget);
    api.failIncoming = false;
    await tester.tap(find.byTooltip('Yenile'));
    await tester.pumpAndSettle();
    expect(find.text('Teslim kaydı doğrulandı.'), findsOneWidget);
    expect(find.textContaining('Doğrulamanın sonucu alınamadı'), findsNothing);
    expect(calls, 1);
  });
  testWidgets('stale delivery row cannot silently open a return scanner',
      (tester) async {
    final api = OwnerApi('Approved');
    var calls = 0;
    await openOwner(tester, api, (_, id, purpose) async {
      calls++;
      return true;
    });
    api.status = 'Active';
    await tapOwner(tester, 'Teslim kodunu okut');
    expect(calls, 0);
    expect(find.text('Teslim kaydı doğrulandı.'), findsOneWidget);
  });
  testWidgets(
      'initial read failure does not claim a verification was submitted',
      (tester) async {
    final api = OwnerApi('Approved')..failStatus = true;
    var calls = 0;
    await openOwner(tester, api, (_, id, purpose) async {
      calls++;
      return true;
    });
    await tapOwner(tester, 'Teslim kodunu okut');
    expect(find.textContaining('Kiralamanın güncel durumu alınamadı'),
        findsOneWidget);
    expect(find.textContaining('Doğrulamanın sonucu alınamadı'), findsNothing);
    expect(calls, 0);
  });
  testWidgets('cancelled owner verification leaves the action usable',
      (tester) async {
    final api = OwnerApi('Approved');
    await openOwner(tester, api, (_, id, purpose) async => null);
    await tapOwner(tester, 'Teslim kodunu okut');
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Teslim kodunu okut'))
            .onPressed,
        isNotNull);
    expect(find.text('Teslim kaydı doğrulandı.'), findsNothing);
  });
}
