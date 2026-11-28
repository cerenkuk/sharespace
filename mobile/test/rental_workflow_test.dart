import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/rental_evidence_page.dart';
import 'package:sharespace_mobile/reservation_api.dart';

class EvidenceApi extends ReservationApi {
  EvidenceApi(this.status) : super(baseUrl: 'http://test');
  final String status;
  @override
  Future<Map<String, dynamic>> getReservation(String id) async =>
      {'status': status};
  @override
  Future<Map<String, dynamic>> evidence(String id) async => {
        'photos': [],
        'reports': [
          {'description': 'hasar yok', 'createdAtUtc': '2026-11-28T18:32:00Z'}
        ],
      };
}

Widget page(String status) => MaterialApp(
        home: RentalEvidencePage(
      reservationId: '5182f723-8c34-4a0b-a4cd-0a5cb4357807',
      status: status,
      api: EvidenceApi(status),
    ));

void main() {
  testWidgets('delivery QR remains disabled until its photo is present',
      (tester) async {
    await tester.pumpWidget(page('Approved'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Teslim QR kodumu göster'), 350);
    final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Teslim QR kodumu göster'));
    expect(button.onPressed, isNull);
    expect(find.text('İade QR kodumu göster'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completed rental has no QR action and retains readable notes',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: page('Completed')));
    await tester.pumpAndSettle();
    expect(find.text('Kiralama tamamlandı'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
        find.text('Notlar ve hasar bildirimi'), 350);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Notlar ve hasar bildirimi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Notlar ve hasar bildirimi'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('hasar yok'), 150,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('hasar yok'), findsOneWidget);
    expect(find.text('İade QR kodumu göster'), findsNothing);
    expect(find.text('Teslim QR kodumu göster'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
