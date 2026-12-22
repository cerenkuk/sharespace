import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/item_detail_page.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_chat.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/reservation_list_page.dart';
import 'phone_revision_test.dart' as fixtures;

class HistoryApi extends ReservationApi {
  HistoryApi() : super(baseUrl: 'https://test');
  int calls = 0;
  @override
  Future<List<Map<String, dynamic>>> list() async {
    calls++;
    return [
      {
        'id': 'active',
        'itemTitle': 'Devam eden eşya',
        'status': 'Active',
        'isRenter': true,
        'startDate': '2026-12-19',
        'endDate': '2026-12-21'
      },
      {
        'id': 'completed',
        'itemTitle': 'Geçmiş sahibi kaydı',
        'status': 'Completed',
        'isRenter': false,
        'startDate': '2026-12-10',
        'endDate': '2026-12-12'
      },
    ];
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  testWidgets(
      'own listing shows ownership instead of contradictory unavailable text',
      (tester) async {
    final api = ItemApi(
        session: fixtures.RevisionSession(),
        client: MockClient((r) async => fixtures.reply({
              ...fixtures.listing(),
              'canReserve': false,
              'bookingStatus': 'owner',
              'isActive': true
            })));
    await tester.pumpWidget(
        MaterialApp(home: ItemDetailPage(itemId: 'item', api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Bu senin ilanın'), findsOneWidget);
    expect(find.text('Bu ilan kiralamaya açık değil'), findsNothing);
    await tester.scrollUntilVisible(find.text('Takvim bugün boş'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('kendi ilanını kiralayamazsın'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inactive listing does not say that dates are bookable',
      (tester) async {
    final api = ItemApi(
        session: fixtures.RevisionSession(),
        client: MockClient((r) async => fixtures.reply({
              ...fixtures.listing(),
              'canReserve': false,
              'bookingStatus': 'inactive',
              'isActive': false
            })));
    await tester.pumpWidget(
        MaterialApp(home: ItemDetailPage(itemId: 'item', api: api)));
    await tester.pumpAndSettle();
    expect(find.text('İlan şu anda kiralamaya kapalı'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('İlan kiralamaya kapalı'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    expect(find.text('Takvim bugün boş'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('favorites show listing cards instead of database identifiers',
      (tester) async {
    final session = fixtures.RevisionSession()..saved = true;
    final items = ItemApi(
        session: session,
        client: MockClient((r) async => fixtures.reply(
            r.url.path.endsWith('/api/items')
                ? [fixtures.listing()]
                : fixtures.listing())));
    final community = CommunityApi(
        client: MockClient(
            (r) async => fixtures.reply({'total': 0, 'messages': 0})));
    await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
            api: session,
            itemApi: items,
            communityApi: community,
            onLogout: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoriler'));
    await tester.pumpAndSettle();
    expect(find.text('Favorilerin'), findsOneWidget);
    expect(find.text(fixtures.listing()['title'] as String), findsOneWidget);
    expect(find.text('İlan item'), findsNothing);
    await tester.tap(find.byTooltip('Favorilerden çıkar'));
    await tester.pumpAndSettle();
    expect(session.saved, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    community.close();
  });
  testWidgets(
      'conversations show previews and unread count without listing every user',
      (tester) async {
    var peopleCalls = 0;
    final api = CommunityApi(client: MockClient((r) async {
      if (r.url.path.endsWith('/people')) {
        peopleCalls++;
        return fixtures.reply([
          {'id': 'new', 'name': 'Yeni kişi'}
        ]);
      }
      return fixtures.reply([
        {
          'id': 'c',
          'peerName': 'Sevgi',
          'unreadCount': 2,
          'lastMessage': {
            'senderId': 'peer',
            'body': 'Son mesaj önizlemesi',
            'createdAt': '2026-12-19T12:00:00Z'
          }
        }
      ]);
    }));
    await tester.pumpWidget(
        MaterialApp(home: ConversationPage(api: api, userId: 'me')));
    await tester.pumpAndSettle();
    expect(find.text('Son mesaj önizlemesi'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(peopleCalls, 0);
    await tester.tap(find.text('Yeni sohbet başlat'));
    await tester.pumpAndSettle();
    expect(peopleCalls, 1);
    expect(find.text('Yeni kişi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
  testWidgets(
      'all rentals restores completed owner records after active filter',
      (tester) async {
    final api = HistoryApi();
    await tester.pumpWidget(MaterialApp(home: ReservationListPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam edenler'));
    await tester.pumpAndSettle();
    expect(find.text('Geçmiş sahibi kaydı'), findsNothing);
    await tester.tap(find.text('Geçmiş'));
    await tester.pumpAndSettle();
    expect(find.text('Geçmiş sahibi kaydı'), findsOneWidget);
    expect(find.text('Devam eden eşya'), findsNothing);
    await tester.tap(find.text('Tümü'));
    await tester.pumpAndSettle();
    expect(api.calls, 2);
    await tester.scrollUntilVisible(find.text('Geçmiş sahibi kaydı'), 180,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Geçmiş sahibi kaydı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
