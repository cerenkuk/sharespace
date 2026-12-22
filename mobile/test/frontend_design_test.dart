import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/design/space_design.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/services/api_client.dart';

class DesignSession extends ApiClient {
  @override
  Future<UserProfile> me() async => UserProfile.fromJson({
        'id': 'u',
        'email': 'test@example.invalid',
        'fullName': 'Test User',
        'roles': ['User']
      });
  @override
  Future<List<String>> favorites() async => [];
}

void main() {
  testWidgets(
      'compact home searches real listings and keeps management in drawer',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = ItemApi(
        client: MockClient((_) async => http.Response(
            jsonEncode([
              {
                'id': '1',
                'ownerId': 'o',
                'categoryId': 'c',
                'categoryName': 'Kitap',
                'title': 'Tasarım kitabı',
                'dailyPrice': 25,
                'depositAmount': 50,
                'city': 'Ankara'
              },
              {
                'id': '2',
                'ownerId': 'o',
                'categoryId': 'd',
                'categoryName': 'Elektronik',
                'title': 'Kamera',
                'dailyPrice': 100,
                'depositAmount': 200,
                'city': 'İstanbul'
              },
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'})));
    await tester.pumpWidget(MaterialApp(
        theme: spaceTheme(),
        home: HomeScreen(api: DesignSession(), itemApi: api, onLogout: () {})));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tasarım kitabı'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Tasarım kitabı'), findsOneWidget);
    expect(find.text('Kamera'), findsOneWidget);
    expect(find.text('Kiralamalarım'), findsNothing);
    await tester.scrollUntilVisible(find.byType(TextField), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.byType(TextField), 'Kamera');
    await tester.pumpAndSettle();
    expect(find.text('Tasarım kitabı'), findsNothing);
    expect(find.text('Kamera'), findsWidgets);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Kiralamalarım'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Gelen talepler'), 120,
        scrollable: find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first);
    expect(find.text('Gelen talepler'), findsOneWidget);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Yapay zekâ asistanı'), -200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Yapay zekâ asistanı'));
    await tester.pumpAndSettle();
    expect(find.text('AI İhtiyaç Asistanı'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('card press animates and triggers its action once',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PressableCard(
                onTap: () => taps++,
                child: const SizedBox(
                    width: 200, height: 100, child: Text('Kart'))))));
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('Kart')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, .97);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });
}
