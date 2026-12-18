import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_pages.dart';
import 'package:sharespace_mobile/services/api_client.dart';

http.Response jsonResponse(Object value) =>
    http.Response(jsonEncode(value), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  setUp(() =>
      SharedPreferences.setMockInitialValues({'token': 'existing-session'}));

  test('community uses the shared API address and current session token',
      () async {
    final tokens = <String?>[];
    final api = CommunityApi(
        session: ApiClient(baseUrl: 'https://shared.test/api'),
        client: MockClient((request) async {
          expect(
              request.url.toString(), 'https://shared.test/api/community/me');
          tokens.add(request.headers['Authorization']);
          return jsonResponse({'id': 'real-user', 'isAdmin': false});
        }));
    await api.object('me');
    await (await SharedPreferences.getInstance())
        .setString('token', 'renewed-session');
    await api.object('me');
    expect(tokens, ['Bearer existing-session', 'Bearer renewed-session']);
    api.close();
  });

  test('expired session produces a login message', () async {
    final api =
        CommunityApi(client: MockClient((_) async => http.Response('', 401)));
    await expectLater(
        api.object('me'),
        throwsA(isA<CommunityException>().having(
            (e) => e.message, 'login guidance', contains('Yeniden giriş'))));
    api.close();
  });

  testWidgets(
      'entry opens with the existing account without another credential form',
      (tester) async {
    final api = CommunityApi(client: MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer existing-session');
      return jsonResponse({'id': 'real-user', 'isAdmin': false});
    }));
    await tester.pumpWidget(MaterialApp(home: CommunityEntry(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Sohbetler'), findsOneWidget);
    expect(find.text('Güven puanım'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Yönetici paneli'), findsNothing);
    expect(tester.takeException(), isNull);
    api.close();
  });

  testWidgets('admin navigation follows the authenticated server role',
      (tester) async {
    final api = CommunityApi(
        client: MockClient(
            (_) async => jsonResponse({'id': 'admin', 'isAdmin': true})));
    await tester.pumpWidget(MaterialApp(home: CommunityEntry(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Yönetici paneli'), findsOneWidget);
    expect(tester.takeException(), isNull);
    api.close();
  });

  testWidgets('entry retries a failed session request without async setState',
      (tester) async {
    var calls = 0;
    final api = CommunityApi(client: MockClient((_) async {
      calls++;
      return calls == 1
          ? http.Response('', 401)
          : jsonResponse({'id': 'real-user', 'isAdmin': false});
    }));
    await tester.pumpWidget(MaterialApp(home: CommunityEntry(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();
    expect(find.text('Sohbetler'), findsOneWidget);
    expect(tester.takeException(), isNull);
    api.close();
  });

  testWidgets('notifications mark only the selected server record as read',
      (tester) async {
    var read = false;
    final api = CommunityApi(client: MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer existing-session');
      if (request.url.path.endsWith('/me')) {
        return jsonResponse({'id': 'renter', 'isAdmin': false});
      }
      if (request.method == 'PUT') {
        expect(request.url.path,
            '/api/community/notifications/notification-1/read');
        read = true;
        return http.Response('', 204);
      }
      return jsonResponse([
        {
          'id': 'notification-1',
          'title': 'Talebiniz onaylandı',
          'createdAt': '2026-12-18T12:00:00Z',
          'readAt': read ? '2026-12-18T12:01:00Z' : null
        }
      ]);
    }));
    await tester.pumpWidget(MaterialApp(home: CommunityEntry(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bildirimler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Talebiniz onaylandı'));
    await tester.pumpAndSettle();
    expect(read, isTrue);
    expect(find.byIcon(Icons.drafts_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
    api.close();
  });
}
