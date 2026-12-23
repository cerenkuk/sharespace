import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_chat.dart';
import 'package:sharespace_mobile/community/notification_page.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/rental_detail_page.dart';
import 'phone_revision_test.dart' as fixtures;

class ReadRetryApi extends CommunityApi {
  ReadRetryApi(http.Client client) : super(client: client);
  @override
  Future<WebSocket> connect() async => throw const SocketException('offline');
}

void main() {
  for (final message in [false, true]) {
    testWidgets(
        'notification opens ${message ? 'the conversation' : 'the rental'} even when read acknowledgement fails',
        (tester) async {
      SharedPreferences.setMockInitialValues(
          {'token': 'test', 'account_id': 'me'});
      final api = ReadRetryApi(MockClient((r) async {
        if (r.method == 'PUT') return http.Response('', 503);
        if (r.url.path.endsWith('/notifications')) {
          return fixtures.reply([
            {
              'id': 'notice',
              'title': 'İşlem bildirimi',
              'kind': message ? 'message' : 'returnVerified',
              'createdAt': '2026-12-22T12:00:00Z',
              'readAt': null,
              if (message) 'conversationId': 'selected-chat',
              if (!message) 'reservationId': 'selected-rental'
            }
          ]);
        }
        return fixtures.reply([]);
      }));
      await tester.pumpWidget(MaterialApp(home: NotificationsPage(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('İşlem bildirimi'));
      await tester.pumpAndSettle();
      if (message) {
        expect(tester.widget<CommunityChat>(find.byType(CommunityChat)).id,
            'selected-chat');
      } else {
        expect(
            tester.widget<RentalDetailPage>(find.byType(RentalDetailPage)).id,
            'selected-rental');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      api.close();
    });
  }
  for (final notifications in [false, true]) {
    testWidgets(
        'read acknowledgement refreshes ${notifications ? 'notification' : 'conversation'} list without reopening',
        (tester) async {
      var read = false;
      final api = CommunityApi(client: MockClient((r) async {
        if (r.method == 'PUT') {
          read = true;
          return http.Response('', 204);
        }
        if (notifications) {
          return fixtures.reply([
            {
              'id': 'notice',
              'title': 'Yeni mesaj',
              'kind': 'message',
              'createdAt': '2026-12-22T12:00:00Z',
              'readAt': read ? '2026-12-22T12:01:00Z' : null
            }
          ]);
        }
        return fixtures.reply([
          {
            'id': 'chat',
            'peerName': 'Sevgi',
            'unreadCount': read ? 0 : 1,
            'lastMessage': null
          }
        ]);
      }));
      await tester.pumpWidget(MaterialApp(
          home: notifications
              ? NotificationsPage(api: api)
              : ConversationPage(api: api, userId: 'me')));
      await tester.pumpAndSettle();
      expect(
          tester
              .widgetList<Badge>(find.byType(Badge))
              .where((b) => b.isLabelVisible)
              .length,
          1);
      await api.request('conversations/chat/read',
          method: 'PUT', body: {'lastMessageId': 'latest'});
      await tester.pumpAndSettle();
      expect(
          tester
              .widgetList<Badge>(find.byType(Badge))
              .where((b) => b.isLabelVisible),
          isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
      api.close();
    });
  }
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  testWidgets('read acknowledgement retries when the listing chat closes',
      (tester) async {
    var writes = 0;
    final api = ReadRetryApi(MockClient((r) async {
      if (r.method == 'PUT') {
        return http.Response('', ++writes == 1 ? 503 : 204);
      }
      return fixtures.reply([
        {
          'id': 'latest',
          'senderId': 'peer',
          'body': 'Merhaba',
          'createdAt': '2026-12-22T12:00:00Z'
        }
      ]);
    }));
    await tester.pumpWidget(MaterialApp(
        home:
            CommunityChat(api: api, id: 'chat', name: 'Sevgi', userId: 'me')));
    await tester.pumpAndSettle();
    expect(writes, 1);
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Sohbet listesi'))));
    api.closeAfterPendingReads();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(writes, 2);
    api.close();
  });
  testWidgets('visible chat retries a failed read acknowledgement',
      (tester) async {
    var writes = 0;
    final api = ReadRetryApi(MockClient((r) async {
      if (r.method == 'PUT') {
        writes++;
        return http.Response('', writes == 1 ? 503 : 204);
      }
      return fixtures.reply([
        {
          'id': 'latest',
          'senderId': 'peer',
          'body': 'Merhaba',
          'createdAt': '2026-12-22T12:00:00Z'
        }
      ]);
    }));
    await tester.pumpWidget(MaterialApp(
        home:
            CommunityChat(api: api, id: 'chat', name: 'Sevgi', userId: 'me')));
    await tester.pumpAndSettle();
    expect(writes, 1);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(writes, 2);
    await tester.pump(const Duration(seconds: 2));
    expect(writes, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });

  testWidgets('read event queues a fresh badge request behind an older request',
      (tester) async {
    final session = fixtures.RevisionSession();
    final first = Completer<http.Response>();
    var reads = 0;
    final api = CommunityApi(
        session: session,
        client: MockClient((r) async {
          if (r.url.path.endsWith('/notifications/unread')) {
            reads++;
            if (reads == 1) return first.future;
            return fixtures.reply({'total': 0, 'messages': 0});
          }
          return http.Response('', 204);
        }));
    final items = ItemApi(
        session: session, client: MockClient((_) async => fixtures.reply([])));
    await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
            api: session, itemApi: items, communityApi: api, onLogout: () {})));
    await tester.pumpAndSettle();
    expect(reads, 1);
    await api.request('conversations/chat/read',
        method: 'PUT', body: {'lastMessageId': 'latest'});
    await tester.pump();
    first.complete(fixtures.reply({'total': 1, 'messages': 1}));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(
        tester
            .widgetList<Badge>(find.byType(Badge))
            .where((b) => b.isLabelVisible),
        isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
}
