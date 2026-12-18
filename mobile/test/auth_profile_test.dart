import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/main.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'package:sharespace_mobile/services/api_client.dart';

class ProfileApi extends ApiClient {
  @override
  Future<UserProfile> me() async => UserProfile.fromJson({
        'id': 'user',
        'email': 'user@example.com',
        'fullName': 'Test User',
        'roles': ['User']
      });
  @override
  Future<List<String>> favorites() async => [];
}

void main() {
  testWidgets('signed-out launch opens welcome and login', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ShareSpaceApp(animateBackground: false));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
  });
  testWidgets('profile tab shows current account and logout clears session',
      (tester) async {
    SharedPreferences.setMockInitialValues({'token': 'example'});
    var loggedOut = false;
    await tester.pumpWidget(MaterialApp(
        home: HomeScreen(api: ProfileApi(), onLogout: () => loggedOut = true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Test User'), findsOneWidget);
    expect(find.text('user@example.com'), findsOneWidget);
    await tester.tap(find.text('Çıkış yap'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
    expect((await SharedPreferences.getInstance()).getString('token'), isNull);
  });
}
