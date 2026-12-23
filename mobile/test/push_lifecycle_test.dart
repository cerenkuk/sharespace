import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/community/community_api.dart';

class FakeMessaging implements PushMessaging {
  final refresh = StreamController<String>.broadcast(sync: true);
  final messages = StreamController<void>.broadcast(sync: true);
  int prepared = 0;
  @override
  Future<void> prepare() async {
    prepared++;
  }

  @override
  Future<String?> getToken() async => 'device-new';
  @override
  Stream<String> get tokenChanges => refresh.stream;
  @override
  Stream<void> get foregroundMessages => messages.stream;
  Future<void> dispose() async {
    await refresh.close();
    await messages.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'leaving community preserves device registration and stops page listeners',
      () async {
    SharedPreferences.setMockInitialValues({'token': 'session'});
    final calls = <String>[];
    final api = CommunityApi(client: MockClient((r) async {
      calls.add(r.method);
      return http.Response('', 204);
    }));
    final sdk = FakeMessaging();
    var foreground = 0;
    final push = CommunityPush(api, () => foreground++, messaging: sdk);
    await push.enable();
    sdk.messages.add(null);
    expect(foreground, 1);
    await push.close();
    sdk.messages.add(null);
    expect(foreground, 1);
    expect(calls, ['PUT']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('push_token'), 'device-new');
    expect(prefs.getBool('push_enabled'), true);
    await sdk.dispose();
    api.close();
  });

  test('startup restores opted-in device and replaces its previous token',
      () async {
    SharedPreferences.setMockInitialValues(
        {'token': 'session', 'push_enabled': true, 'push_token': 'device-old'});
    final calls = <String>[];
    final api = CommunityApi(client: MockClient((r) async {
      calls.add('${r.method}:${jsonDecode(r.body)['token']}');
      expect(r.headers['Authorization'], 'Bearer session');
      return http.Response('', 204);
    }));
    final sdk = FakeMessaging();
    final push = CommunityPush(api, () {}, messaging: sdk);
    await push.restore();
    expect(calls, ['PUT:device-new', 'DELETE:device-old']);
    expect(sdk.prepared, 1);
    await push.close();
    await sdk.dispose();
    api.close();
  });

  test('startup does not register a device without prior opt-in', () async {
    SharedPreferences.setMockInitialValues({'token': 'session'});
    final api = CommunityApi(
        client:
            MockClient((_) async => throw StateError('No network expected')));
    final sdk = FakeMessaging();
    final push = CommunityPush(api, () {}, messaging: sdk);
    await push.restore();
    expect(sdk.prepared, 0);
    await push.close();
    await sdk.dispose();
    api.close();
  });
}
