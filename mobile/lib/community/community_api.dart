import '../services/api_client.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class CommunityApi {
  CommunityApi({ApiClient? session, String? baseUrl, http.Client? client})
      : _session = session ?? ApiClient(),
        _client = client ?? http.Client(),
        baseUrl = baseUrl ?? (session ?? ApiClient()).serverBaseUrl;
  final String baseUrl;
  final ApiClient _session;
  final http.Client _client;
  Future<Map<String, String>> _headers() => _session.authorizationHeaders();
  void close() => _client.close();

  Future<dynamic> request(String path,
      {String method = 'GET', Json? body}) async {
    final request =
        http.Request(method, Uri.parse('$baseUrl/api/community/$path'));
    request.headers.addAll(await _headers());
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 204) return null;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(response.body);
      }
      final message = switch (response.statusCode) {
        400 => 'Girilen bilgileri kontrol edin.',
        401 => 'Oturumunuzun süresi dolmuş. Yeniden giriş yapın.',
        403 => 'Bu işlem için yetkiniz yok.',
        404 => 'Kayıt bulunamadı.',
        409 => 'Bu işlem daha önce yapılmış olabilir.',
        _ => 'Sunucu isteği tamamlayamadı.',
      };
      throw CommunityException(message);
    } on TimeoutException {
      throw const CommunityException('Sunucu zamanında yanıt vermedi.');
    } on http.ClientException {
      throw const CommunityException('Sunucuya ulaşılamadı.');
    }
  }

  Future<Json> object(String path) async => await request(path) as Json;
  Future<List<Json>> list(String path) async =>
      (await request(path) as List).cast<Json>();

  Future<WebSocket> connect() async {
    final uri = Uri.parse('$baseUrl/hubs/community');
    return WebSocket.connect(
      uri.replace(scheme: uri.scheme == 'https' ? 'wss' : 'ws').toString(),
      headers: await _headers(),
    ).timeout(
      const Duration(seconds: 8),
      onTimeout: () =>
          throw const CommunityException('Canlı bağlantı kurulamadı.'),
    );
  }
}

class CommunityException implements Exception {
  const CommunityException(this.message);
  final String message;

  @override
  String toString() => message;
}

String communityError(Object error) => error is CommunityException
    ? error.message
    : 'İşlem tamamlanamadı. Tekrar deneyin.';

class CommunityPush {
  CommunityPush(this.api, this.onNotification);

  final CommunityApi api;
  final void Function() onNotification;
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground;
  String? _token;

  Future<void> enable() async {
    if (!Platform.isAndroid ||
        !const bool.fromEnvironment('COMMUNITY_FIREBASE')) {
      throw const CommunityException(
          'Anlık bildirimler bu cihazda kullanılamıyor. Bildirimlerini uygulamada görebilirsin.');
    }

    if (Firebase.apps.isEmpty) {
      try {
        await Firebase.initializeApp();
      } on FirebaseException {
        throw const CommunityException(
            'Anlık bildirimler şu anda kullanılamıyor.');
      }
    }

    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      throw const CommunityException('Telefon bildirim izni vermedi.');
    }
    final token = await messaging.getToken();
    if (token == null) throw const CommunityException('Cihaz kaydedilemedi.');
    await _register(token);
    _refresh ??= messaging.onTokenRefresh.listen((token) async {
      try {
        await _register(token);
      } catch (_) {
        // The notifications screen can retry registration.
      }
    });
    _foreground ??= FirebaseMessaging.onMessage.listen((_) => onNotification());
  }

  Future<void> _register(String token) async {
    await api.request('push-devices', method: 'PUT', body: {'token': token});
    final previous = _token;
    _token = token;
    if (previous != null && previous != token) {
      await api
          .request('push-devices', method: 'DELETE', body: {'token': previous});
    }
  }

  Future<void> close() async {
    await _refresh?.cancel();
    await _foreground?.cancel();
    final token = _token;
    if (token != null) {
      try {
        await api
            .request('push-devices', method: 'DELETE', body: {'token': token});
      } finally {
        await FirebaseMessaging.instance.deleteToken();
      }
    }
  }
}
