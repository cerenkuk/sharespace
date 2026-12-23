import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/services/api_client.dart';

http.Response jsonResponse(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status,
        headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('Google identity is exchanged for a persistent ShareSpace session',
      () async {
    final api = ApiClient(
        baseUrl: 'https://example.test/api',
        googleTokenProvider: (clientId) async {
          expect(clientId, 'web-client-id');
          return 'google-identity-token';
        },
        client: MockClient((request) async {
          if (request.url.path.endsWith('/providers')) {
            return jsonResponse(
                {'googleEnabled': true, 'googleClientId': 'web-client-id'});
          }
          expect(request.url.path, '/api/auth/google');
          expect(
              jsonDecode(request.body), {'idToken': 'google-identity-token'});
          return jsonResponse({
            'token': 'sharespace-access',
            'refreshToken': 'sharespace-refresh',
            'userId': 'me'
          });
        }));
    await api.signInWithGoogle();
    final saved = await SharedPreferences.getInstance();
    final credentials = jsonDecode(saved.getString('session_credentials')!);
    expect(credentials['refreshToken'], 'sharespace-refresh');
    expect(saved.getString('token'), 'sharespace-access');
    expect(saved.getString('account_id'), 'me');
  });

  test('unconfigured Google login never launches the native account selector',
      () async {
    var selected = false;
    final api = ApiClient(
        baseUrl: 'https://example.test/api',
        googleTokenProvider: (_) async {
          selected = true;
          return 'unused';
        },
        client:
            MockClient((_) async => jsonResponse({'googleEnabled': false})));
    await expectLater(api.signInWithGoogle(), throwsException);
    expect(selected, isFalse);
    expect((await SharedPreferences.getInstance()).getString('token'), isNull);
  });

  test('password change sends current proof and persists rotated credentials',
      () async {
    SharedPreferences.setMockInitialValues({'token': 'old-access'});
    final api = ApiClient(
        baseUrl: 'https://example.test/api',
        client: MockClient((request) async {
          expect(request.method, 'PUT');
          expect(request.url.path, '/api/me/password');
          expect(request.headers['Authorization'], 'Bearer old-access');
          expect(jsonDecode(request.body), {
            'currentPassword': 'OldPassword123',
            'newPassword': 'NewPassword123'
          });
          return jsonResponse({
            'token': 'new-access',
            'refreshToken': 'new-refresh',
            'userId': 'me'
          });
        }));
    await api.changePassword('OldPassword123', 'NewPassword123');
    expect((await SharedPreferences.getInstance()).getString('token'),
        'new-access');
  });
}
