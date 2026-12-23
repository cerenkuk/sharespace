import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/main.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/services/api_client.dart';

class UnavailableApi extends ApiClient {
  UnavailableApi({this.expired = false});
  final bool expired;
  @override
  Future<UserProfile> me() async {
    if (expired) throw SessionExpiredException();
    throw const SocketException('Test backend offline');
  }
}

void main() {
  testWidgets('temporary backend failure preserves the account session',
      (tester) async {
    SharedPreferences.setMockInitialValues({'token': 'saved-account'});
    await tester.pumpWidget(
        ShareSpaceApp(animateBackground: false, session: UnavailableApi()));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('token'),
        'saved-account');
    expect(tester.takeException(), isNull);
  });
  testWidgets('explicit expired session still clears credentials',
      (tester) async {
    SharedPreferences.setMockInitialValues({'token': 'expired-account'});
    await tester.pumpWidget(ShareSpaceApp(
        animateBackground: false, session: UnavailableApi(expired: true)));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);
    expect((await SharedPreferences.getInstance()).getString('token'), isNull);
    expect(tester.takeException(), isNull);
  });
}
