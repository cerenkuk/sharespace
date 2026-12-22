import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/services/api_client.dart';
import 'package:sharespace_mobile/test_payment_page.dart';
import 'package:sharespace_mobile/design/password_input.dart';

void main() {
  setUp(
      () => SharedPreferences.setMockInitialValues({'token': 'test-session'}));

  test('only the two documented simulator cards are accepted', () {
    expect(testCardScenario('4242 4242 4242 4242', '12/30', '123'), 'success');
    expect(testCardScenario('4000000000000002', '12/30', '123'), 'decline');
    expect(testCardScenario('5555555555554444', '12/30', '123'), isNull);
    expect(testCardScenario('4242424242424242', '01/20', '123'), isNull);
    expect(testCardScenario('4242424242424242', '12/30', '999'), isNull);
  });

  testWidgets('password visibility can be toggled without changing its value',
      (tester) async {
    final controller = TextEditingController(text: 'SamplePassword');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PasswordInput(controller: controller, label: 'Şifre'))));
    expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    await tester.tap(find.byTooltip('Şifreyi göster'));
    await tester.pump();
    expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
    expect(controller.text, 'SamplePassword');
    await tester.tap(find.byTooltip('Şifreyi gizle'));
    await tester.pump();
    expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  for (final width in [320.0, 800.0]) {
    for (final scenario in ['success', 'decline']) {
      testWidgets(
          'manual card $scenario fits width $width with large text and sends no card data',
          (tester) async {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var paid = false;
        final posted = <Map<String, dynamic>>[];
        final client = MockClient((request) async {
          if (request.method == 'POST') {
            posted.add(jsonDecode(request.body) as Map<String, dynamic>);
            paid = scenario == 'success';
            return http.Response(
                jsonEncode({
                  'id': 'test-payment',
                  'status': paid ? 'Succeeded' : 'Failed'
                }),
                200);
          }
          return http.Response(
              jsonEncode({
                'title': 'Test eşya',
                'rentalAmount': 300,
                'depositAmount': 250,
                'totalAmount': 550,
                'canPay': !paid,
                'canRefund': false,
                'payments': [],
              }),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        });
        final session = ApiClient(baseUrl: 'https://example.test/api');
        await tester.pumpWidget(MaterialApp(
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.7)),
                child: child!),
            home: TestPaymentPage(
                reservationId: 'reservation',
                session: session,
                api: TestPaymentApi(session: session, client: client))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ListView), findsOneWidget,
            reason: tester
                .widgetList<Text>(find.byType(Text))
                .map((x) => x.data)
                .join(' | '));
        final scroll = find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first;
        expect(find.text('Ödeme'), findsOneWidget);
        for (final entry in {
          'test-card-holder': 'AYŞE YILMAZ',
          'test-card-number': scenario == 'success'
              ? '4242 4242 4242 4242'
              : '4000 0000 0000 0002',
          'test-card-expiry': '12/30',
          'test-card-cvv': '123',
        }.entries) {
          final field = find.byKey(Key(entry.key));
          await tester.scrollUntilVisible(field, 180, scrollable: scroll);
          await tester.enterText(field, entry.value);
        }
        final pay = find.widgetWithText(FilledButton, 'Ödemeyi tamamla');
        await tester.scrollUntilVisible(pay, 250, scrollable: scroll);
        await tester.tap(pay);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(posted, hasLength(1));
        expect(posted.single.keys.toSet(), {'attemptId', 'scenario'});
        expect(posted.single['scenario'], scenario);
        expect(jsonEncode(posted), isNot(contains('4242')));
        expect(jsonEncode(posted), isNot(contains('123')));
        expect(jsonEncode(posted), isNot(contains('AYŞE')));
        final result = find.text(
            scenario == 'success' ? 'Ödeme tamamlandı' : 'Ödeme reddedildi');
        await tester.scrollUntilVisible(result, -180, scrollable: scroll);
        expect(result, findsOneWidget);
      });
    }
  }
}
