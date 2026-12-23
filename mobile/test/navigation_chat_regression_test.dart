import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_chat.dart';
import 'package:sharespace_mobile/design/space_avatar.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/screens/user_pages.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'phone_revision_test.dart' as fixtures;

class OfflineChatApi extends CommunityApi {
  OfflineChatApi()
      : super(
            client: MockClient((r) async => fixtures.reply(r.method == 'PUT'
                ? {}
                : [
                    {
                      'id': 'new',
                      'senderId': 'me',
                      'body': 'Yeni cevap',
                      'createdAt': '2026-12-19T14:24:00Z'
                    },
                    {
                      'id': 'old',
                      'senderId': 'peer',
                      'body': 'Eski soru',
                      'createdAt': '2026-12-19T14:22:00Z'
                    },
                  ])));
  @override
  Future<WebSocket> connect() async => throw const SocketException('offline');
}

class PhotoSession extends fixtures.RevisionSession {
  @override
  Future<UserProfile> me() async => const UserProfile(
      id: 'me',
      email: 'test@example.invalid',
      fullName: 'Test',
      photoUrl: '/uploads/profiles/test.jpg');
}

class RecoveringSession extends fixtures.RevisionSession {
  int attempts = 0;
  @override
  Future<String?> accountId() async {
    if (++attempts == 1) throw const SocketException('temporary failure');
    return 'me';
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  testWidgets('chat entry stays open and retries a temporary identity failure',
      (tester) async {
    final session = RecoveringSession();
    final api = CommunityApi(
        session: session, client: MockClient((r) async => fixtures.reply([])));
    await tester.pumpWidget(MaterialApp(home: ConversationEntryPage(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Sohbetler yüklenemedi. Bağlantını kontrol et.'),
        findsOneWidget);
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.text('Yeni sohbet başlat'), findsOneWidget);
    expect(session.attempts, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
  testWidgets('profile editor resolves the saved photo into a square avatar',
      (tester) async {
    final session = PhotoSession();
    await tester.pumpWidget(MaterialApp(home: ProfileEditScreen(api: session)));
    await tester.pumpAndSettle();
    final avatar = tester.widget<SpaceAvatar>(find.byType(SpaceAvatar));
    expect(avatar.url, session.resolvePhotoUrl('/uploads/profiles/test.jpg'));
    expect(tester.getSize(find.byType(SpaceAvatar)), const Size(96, 96));
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.cover);
    expect((image.image as NetworkImage).url, avatar.url);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('chat displays older messages above newer messages',
      (tester) async {
    final api = OfflineChatApi();
    await tester.pumpWidget(MaterialApp(
        home:
            CommunityChat(api: api, id: 'chat', name: 'Sevgi', userId: 'me')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Eski soru')).dy,
        lessThan(tester.getTopLeft(find.text('Yeni cevap')).dy));
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
  testWidgets('home resets search and keeps favorites and profile independent',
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
    await tester.enterText(find.byType(TextField).first, 'bulunmayan');
    await tester.tap(find.text('Ana sayfa'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '');
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favoriler'));
    await tester.pumpAndSettle();
    expect(find.text('Favorilerin'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Favorilerin'), findsNothing);
    expect(find.text('Profili düzenle'), findsOneWidget);
    final avatar =
        find.byWidgetPredicate((w) => w is SpaceAvatar && w.radius == 44);
    expect(tester.getSize(avatar), const Size(88, 88));
    await tester.tap(find.text('Ana sayfa'));
    await tester.pumpAndSettle();
    expect(find.text('Profili düzenle'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    community.close();
  });
}
