import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/owner_trust_card.dart';
import 'phone_revision_test.dart' as fixtures;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  testWidgets('home filters send city and price query and survive refresh',
      (tester) async {
    final queries = <Map<String, String>>[];
    final session = fixtures.RevisionSession();
    final api = ItemApi(
        session: session,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/categories')) return fixtures.reply([]);
          queries.add(r.url.queryParameters);
          return fixtures.reply([]);
        }));
    final community = CommunityApi(
        client: MockClient(
            (r) async => fixtures.reply({'total': 0, 'messages': 0})));
    await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
            api: session,
            itemApi: api,
            communityApi: community,
            onLogout: () {})));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'kamera');
    await tester.tap(find.byTooltip('Gelişmiş filtreleme'));
    await tester.pumpAndSettle();
    expect(find.text('Gelişmiş Filtreleme'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Şehir veya İlçe (ör. Erzurum)'),
        'Ankara');
    await tester.enterText(
        find.widgetWithText(TextField, 'Min Fiyat (₺)'), '100,5');
    await tester.enterText(
        find.widgetWithText(TextField, 'Max Fiyat (₺)'), '500');
    await tester.ensureVisible(find.text('Uygula'));
    await tester.tap(find.text('Uygula'));
    await tester.pumpAndSettle();
    expect(queries.last['city'], 'Ankara');
    expect(queries.last['minPrice'], '100.5');
    expect(queries.last['maxPrice'], '500.0');
    expect(queries.last['keyword'], 'kamera');
    await tester.tap(find.byTooltip('Yenile'));
    await tester.pumpAndSettle();
    expect(queries.last['city'], 'Ankara');
    await tester.pumpWidget(const SizedBox.shrink());
    community.close();
  });
  for (final score in [92, null]) {
    testWidgets('owner trust displays real score or insufficient data: $score',
        (tester) async {
      final api = ItemApi(client: MockClient((r) async {
        expect(r.url.path, '/api/community/users/owner/trust');
        return fixtures.reply({
          'name': 'İlan sahibi Test',
          'score': score,
          'label': 'Yüksek güven',
          'completedRentals': score == null ? 0 : 5,
          'minimumCompleted': 3
        });
      }));
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: OwnerTrustCard(api: api, ownerId: 'owner'))));
      await tester.pumpAndSettle();
      expect(find.text('İlan sahibi Test'), findsOneWidget);
      expect(find.textContaining(score == null ? 'Yetersiz veri' : '92 / 100'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
