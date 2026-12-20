import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/services/api_client.dart';

String jwt(int seconds) => 'header.${base64Url.encode(utf8.encode(jsonEncode({
          'exp': DateTime.now().millisecondsSinceEpoch ~/ 1000 + seconds
        }))).replaceAll('=', '')}.signature';
Map<String, dynamic> credentials(int seconds, String refresh) =>
    {'token': jwt(seconds), 'refreshToken': refresh, 'userId': 'me'};
http.Response reply(Object data, [int status = 200]) =>
    http.Response(jsonEncode(data), status);
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'new client renews an expired saved session once for concurrent requests',
      () async {
    var calls = 0;
    final login = ApiClient(
        baseUrl: 'https://test/api',
        client: MockClient((r) async => reply(credentials(-1, 'first'))));
    await login.login('test@example.invalid', 'Password123');
    final renewed = credentials(7200, 'second');
    final api = ApiClient(
        baseUrl: 'https://test/api',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/refresh')) {
            calls++;
            expect(jsonDecode(r.body)['refreshToken'], 'first');
            return reply(renewed);
          }
          expect(r.headers['Authorization'], 'Bearer ${renewed['token']}');
          return reply({
            'id': 'me',
            'email': 'test@example.invalid',
            'fullName': 'Test'
          });
        }));
    final headers =
        await Future.wait(List.generate(5, (_) => api.authorizationHeaders()));
    expect(calls, 1);
    expect(
        headers
            .every((h) => h['Authorization'] == 'Bearer ${renewed['token']}'),
        isTrue);
    expect((await api.me()).id, 'me');
    expect(
        (await ApiClient(baseUrl: 'https://test/api')
            .authorizationHeaders())['Authorization'],
        'Bearer ${renewed['token']}');
  });
  test('temporary refresh failure preserves credentials for a later retry',
      () async {
    final old = credentials(-1, 'keep');
    SharedPreferences.setMockInitialValues(
        {'token': old['token'], 'session_credentials': jsonEncode(old)});
    var calls = 0;
    final api = ApiClient(
        baseUrl: 'https://temporary/api',
        client: MockClient((r) async =>
            ++calls == 1 ? reply({}, 503) : reply(credentials(7200, 'new'))));
    await expectLater(api.authorizationHeaders(), throwsException);
    expect(
        jsonDecode((await SharedPreferences.getInstance())
            .getString('session_credentials')!)['refreshToken'],
        'keep');
    expect((await api.authorizationHeaders())['Authorization'],
        startsWith('Bearer '));
    expect(calls, 2);
  });
  test('logout revokes refresh token and clears the saved session', () async {
    final old = credentials(7200, 'logout');
    SharedPreferences.setMockInitialValues({
      'token': old['token'],
      'account_id': 'me',
      'session_credentials': jsonEncode(old)
    });
    var revoked = false;
    final api = ApiClient(client: MockClient((r) async {
      expect(r.url.path, '/api/auth/logout');
      expect(jsonDecode(r.body)['refreshToken'], 'logout');
      revoked = true;
      return http.Response('', 204);
    }));
    await api.clearSession();
    expect(revoked, isTrue);
    expect(await api.hasSession(), isFalse);
    expect((await api.authorizationHeaders()).containsKey('Authorization'),
        isFalse);
  });
  test('late refresh cannot restore the session after logout', () async {
    final old = credentials(-1, 'old');
    SharedPreferences.setMockInitialValues(
        {'token': old['token'], 'session_credentials': jsonEncode(old)});
    final pending = Completer<http.Response>();
    final started = Completer<void>();
    final api = ApiClient(
        baseUrl: 'https://race/api',
        client: MockClient((r) async {
          if (r.url.path.endsWith('/refresh')) {
            started.complete();
            return pending.future;
          }
          return http.Response('', 204);
        }));
    final expectation = expectLater(
        api.authorizationHeaders(), throwsA(isA<SessionExpiredException>()));
    await started.future;
    await api.clearSession();
    pending.complete(reply(credentials(7200, 'late')));
    await expectation;
    expect(await api.hasSession(), isFalse);
  });
  test('tablet connection reset retries login and persists successful session',
      () async {
    var calls = 0;
    final api = ApiClient(client: MockClient((r) async {
      if (++calls == 1) throw http.ClientException('Connection reset by peer');
      return reply(credentials(7200, 'tablet'));
    }));
    await api.login('test@example.invalid', 'Password123');
    expect(calls, 2);
    expect(await api.hasSession(), isTrue);
  });
  test('persistent connection failures show a readable message', () async {
    final api = ApiClient(
        client: MockClient(
            (r) async => throw http.ClientException('reset internal-host')));
    await expectLater(
        api.login('test@example.invalid', 'Password123'),
        throwsA(predicate((e) =>
            e.toString().contains('Bağlantı kesildi') &&
            !e.toString().contains('internal-host'))));
  });
}
