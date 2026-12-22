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
    testWidgets(
        'test card form fits width $width with large text and sends no card data',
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
          paid = true;
          return http.Response(
              jsonEncode({'id': 'test-payment', 'status': 'Succeeded'}), 200);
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
      await tester.scrollUntilVisible(
          find.text('Başarılı test kartını doldur'), 250,
          scrollable: scroll);
      await tester.tap(find.text('Başarılı test kartını doldur'));
      await tester.pumpAndSettle();
      final pay = find.widgetWithText(FilledButton, 'Test ödemesini tamamla');
      await tester.scrollUntilVisible(pay, 250, scrollable: scroll);
      await tester.tap(pay);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(posted, hasLength(1));
      expect(posted.single.keys.toSet(), {'attemptId', 'scenario'});
      expect(posted.single['scenario'], 'success');
      expect(jsonEncode(posted), isNot(contains('4242')));
      expect(jsonEncode(posted), isNot(contains('123')));
    });
  }
}
