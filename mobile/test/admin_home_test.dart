import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/community/admin_activity_charts.dart';
import 'package:http/testing.dart';
import 'responsive_pages_test.dart' as fixtures;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(
      {'token': 'test', 'account_id': 'me'}));
  for (final admin in [false, true]) {
    testWidgets('home selects administrator dashboard only for admin=$admin',
        (tester) async {
      final session =
          admin ? fixtures.LayoutAdminSession() : fixtures.LayoutSession();
      final community = fixtures.LayoutCommunity(session);
      final items =
          ItemApi(session: session, client: MockClient(fixtures.respond));
      await tester.pumpWidget(MaterialApp(
          home: HomeScreen(
              api: session,
              itemApi: items,
              communityApi: community,
              onLogout: () {})));
      await tester.pumpAndSettle();
      if (admin) {
        expect(find.text('Yönetici paneli'), findsOneWidget);
        expect(find.text('Son 6 ayın grafikleri'), findsOneWidget);
        expect(
            find.byKey(const ValueKey('activity-bars-users')), findsOneWidget);
        expect(find.text('YZ Asistanı'), findsNothing);
        await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'İlanlar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'İlanlar'));
        await tester.pumpAndSettle();
        final chart = tester.widget<CustomPaint>(
            find.byKey(const ValueKey('activity-bars-listings')));
        expect((chart.painter! as ActivityBarsPainter).values, [12345]);
      } else {
        expect(find.text('YZ Asistanı'), findsOneWidget);
        expect(find.text('Yönetici paneli'), findsNothing);
      }
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      if (admin) {
        await tester.scrollUntilVisible(
            find.descendant(
                of: find.byType(Drawer),
                matching: find.text('Yönetici paneli')),
            100,
            scrollable: find
                .descendant(
                    of: find.byType(Drawer), matching: find.byType(Scrollable))
                .first);
        expect(
            find.descendant(
                of: find.byType(Drawer),
                matching: find.text('Yönetici paneli')),
            findsOneWidget);
      } else {
        expect(find.text('Yönetici paneli'), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      community.close();
    });
  }
  testWidgets('zero activity is shown honestly without fabricated chart bars',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AdminActivityChart(rows: const [
      {'date': '2026-12-22', 'users': 0}
    ], metric: 'users', title: 'Yeni kullanıcılar'))));
    expect(find.text('Seçilen tarihlerde kayıt yok.'), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-bars-users')), findsNothing);
    expect(find.text('Toplam: 0'), findsOneWidget);
  });
}
