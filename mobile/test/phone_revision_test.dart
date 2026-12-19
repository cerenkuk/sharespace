import 'package:sharespace_mobile/item_reviews_section.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/screens/user_pages.dart';
import 'package:sharespace_mobile/rental_detail_page.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/availability.dart';
import 'package:sharespace_mobile/design/space_design.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/item_detail_page.dart';
import 'package:sharespace_mobile/my_items_page.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'package:sharespace_mobile/services/api_client.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_chat.dart';
import 'package:sharespace_mobile/community/notification_page.dart';

Map<String, dynamic> listing() => {
      'id': 'item',
      'ownerId': 'owner',
      'categoryId': 'c',
      'categoryName': 'Elektronik & Projeksiyon ve aksesuarlar',
      'title': 'Uzun başlıklı yeni eklenmiş örnek eşya ilanı',
      'dailyPrice': 200,
      'depositAmount': 250,
      'description': 'Örnek',
      'condition': 'Çok İyi',
      'city': 'Ankara',
      'district': 'Çankaya',
      'images': [],
      'unavailableRanges': [],
      'canReserve': true,
      'isActive': true
    };
http.Response reply(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

class RevisionSession extends ApiClient {
  bool saved = false;
  @override
  Future<List<dynamic>> rentalHistory() async => [
        {
          'id': 'rental',
          'itemTitle': 'Geçmiş eşya',
          'status': 'Completed',
          'startDate': '2026-12-19',
          'endDate': '2026-12-20'
        }
      ];
  @override
  Future<List<String>> favorites() async => saved ? ['item'] : [];
  @override
  Future<UserProfile> me() async => const UserProfile(
      id: 'renter', email: 'test@example.invalid', fullName: 'Test');
  @override
  Future<void> toggleFavorite(String id, bool add) async {
    saved = add;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  test('availability rejects past dates and gaps crossing a blocked period',
      () {
    final today = DateTime(2026, 12, 19);
    final periods = [
      UnavailablePeriod(today, today.add(const Duration(days: 2))),
      UnavailablePeriod(today.add(const Duration(days: 2)),
          today.add(const Duration(days: 4)))
    ];
    expect(nextAvailableDay(periods, today: today), DateTime(2026, 12, 24));
    expect(
        canBookDates(DateTime(2026, 12, 18), today, [], today: today), isFalse);
    expect(canBookDates(today, DateTime(2026, 12, 25), periods, today: today),
        isFalse);
    expect(
        canBookDates(DateTime(2026, 12, 24), DateTime(2026, 12, 25), periods,
            today: today),
        isTrue);
    expect(istanbulToday(DateTime.utc(2026, 12, 18, 22)), today);
  });
  for (final width in [320.0, 600.0]) {
    testWidgets(
        'edit listing fits ${width}px with large text and long categories',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = ItemApi(
          client:
              MockClient((r) async => reply(r.url.path.endsWith('categories')
                  ? [
                      {
                        'id': 'c',
                        'name': 'Elektronik & Projeksiyon ve aksesuarlar',
                        'slug': 'elektronik'
                      }
                    ]
                  : [listing()])));
      await tester.pumpWidget(MaterialApp(
          theme: spaceTheme(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!),
          home: MyItemsPage(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Düzenle'));
      await tester.pumpAndSettle();
      expect(find.text('İlanı Düzenle'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Kondisyon'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('İptal'));
      await tester.pumpAndSettle();
    });
  }
  testWidgets(
      'listing detail can toggle a favorite and offers direct owner messaging',
      (tester) async {
    final session = RevisionSession();
    final api = ItemApi(
        session: session, client: MockClient((r) async => reply(listing())));
    await tester.pumpWidget(MaterialApp(
        theme: spaceTheme(), home: ItemDetailPage(itemId: 'item', api: api)));
    await tester.pumpAndSettle();
    expect(find.text('İlan sahibine mesaj gönder'), findsOneWidget);
    await tester.tap(find.byTooltip('Favorilere ekle'));
    await tester.pumpAndSettle();
    expect(session.saved, isTrue);
    expect(find.byTooltip('Favorilerden çıkar'), findsOneWidget);
    await tester.tap(find.byTooltip('Favorilerden çıkar'));
    await tester.pumpAndSettle();
    expect(session.saved, isFalse);
  });
  testWidgets(
      'message notification opens its exact conversation and focused message',
      (tester) async {
    var read = false;
    final api = CommunityApi(client: MockClient((r) async {
      if (r.method == 'PUT') {
        read = true;
        return http.Response('', 204);
      }
      if (r.url.path.endsWith('/me')) return reply({'id': 'me'});
      if (r.url.path.endsWith('/conversations')) {
        return reply([
          {'id': 'conversation', 'peerName': 'İlan sahibi'}
        ]);
      }
      if (r.url.path.endsWith('/messages')) {
        return reply([
          {
            'id': 'message',
            'conversationId': 'conversation',
            'senderId': 'owner',
            'body': 'Hedef mesaj',
            'createdAt': '2026-12-19T12:00:00Z'
          }
        ]);
      }
      return reply([
        {
          'id': 'notification',
          'title': 'Yeni mesaj',
          'kind': 'message',
          'createdAt': '2026-12-19T12:00:00Z',
          'readAt': null,
          'conversationId': 'conversation',
          'messageId': 'message'
        }
      ]);
    }));
    await tester.pumpWidget(MaterialApp(home: NotificationsPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeni mesaj'));
    await tester.pumpAndSettle();
    expect(read, isTrue);
    final chat = tester.widget<CommunityChat>(find.byType(CommunityChat));
    expect(chat.id, 'conversation');
    expect(chat.focusMessageId, 'message');
    expect(find.text('Hedef mesaj'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    api.close();
  });
  testWidgets(
      'home fits narrow large-text display and shows notification and message counts',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final community = CommunityApi(client: MockClient((r) async {
      if (r.url.path.endsWith('unread')) {
        return reply({'total': 4, 'messages': 2});
      }
      return reply([]);
    }));
    final items = ItemApi(
        client: MockClient((r) async => reply([
              listing(),
              {...listing(), 'id': 'item-2', 'description': '[DEMO] Örnek'}
            ])));
    await tester.pumpWidget(MaterialApp(
        theme: spaceTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!),
        home: HomeScreen(
            api: RevisionSession(),
            itemApi: items,
            communityApi: community,
            onLogout: () {})));
    await tester.pumpAndSettle();
    expect(find.text('4'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Kiralamalarım'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const PageStorageKey('home-dashboard')),
        const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Mesajlar'));
    await tester.pumpAndSettle();
    expect(find.text('Sohbetler'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    community.close();
  });
  testWidgets('rental history row opens the selected rental detail',
      (tester) async {
    await tester.pumpWidget(
        MaterialApp(home: RentalHistoryScreen(api: RevisionSession())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Geçmiş eşya'));
    await tester.pumpAndSettle();
    expect(tester.widget<RentalDetailPage>(find.byType(RentalDetailPage)).id,
        'rental');
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'listing reviews display summary and comments and load the next page',
      (tester) async {
    final api = ItemApi(client: MockClient((request) async {
      final page = int.parse(request.url.queryParameters['page']!);
      return reply({
        'count': 2,
        'averageStars': 4.5,
        'hasMore': page == 0,
        'reviews': [
          {
            'id': 'review-$page',
            'authorName': 'Kiracı $page',
            'stars': page == 0 ? 5 : 4,
            'comment': 'Yorum $page'
          }
        ]
      });
    }));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView(
                children: [ItemReviewsSection(api: api, itemId: 'item')]))));
    await tester.pumpAndSettle();
    expect(find.text('4.5 / 5'), findsOneWidget);
    expect(find.text('Yorum 0'), findsOneWidget);
    await tester.tap(find.text('Diğer yorumları göster'));
    await tester.pumpAndSettle();
    expect(find.text('Yorum 1'), findsOneWidget);
    expect(find.text('Diğer yorumları göster'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
