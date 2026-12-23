import '../services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

class CommunityApi {
  static final _readUpdates = StreamController<String>.broadcast();
  static Stream<String> get readChanges => _readUpdates.stream;
  CommunityApi({ApiClient? session, String? baseUrl, http.Client? client})
      : _session = session ?? ApiClient(),
        _client = client ?? http.Client(),
        baseUrl = baseUrl ?? (session ?? ApiClient()).serverBaseUrl;
  final String baseUrl;
  final ApiClient _session;
  ApiClient get session => _session;
  Future<String> currentUserId() async {
    final saved =
        (await SharedPreferences.getInstance()).getString('account_id');
    return saved ?? (await object('me'))['id'] as String;
  }

  final http.Client _client;
  final _pendingReads = <String, ({Json? body, String? userId})>{};
  Timer? _readRetry;
  Timer? _closeDeadline;
  bool _flushingReads = false;
  bool _closed = false;
  Future<Map<String, String>> _headers() => _session.authorizationHeaders();
  void close() {
    _closed = true;
    _readRetry?.cancel();
    _closeDeadline?.cancel();
    _pendingReads.clear();
    _client.close();
  }

  // A chat opened from an item has its own client. Let a pending read finish
  // even after the route closes, with a bounded lifetime if the API is offline.
  void closeAfterPendingReads() {
    if (_closed) return;
    if (_pendingReads.isEmpty) {
      close();
    } else {
      _closeDeadline ??= Timer(const Duration(seconds: 30), close);
    }
  }

  Future<void> markConversationRead(String conversationId, String messageId,
      {required String userId}) async {
    if (_closed) return;
    _pendingReads['conversations/$conversationId/read'] =
        (body: {'lastMessageId': messageId}, userId: userId);
    await _flushReads();
  }

  Future<void> markNotificationRead(String notificationId) async {
    final account =
        (await SharedPreferences.getInstance()).getString('account_id');
    if (_closed) return;
    _pendingReads['notifications/$notificationId/read'] =
        (body: null, userId: account);
    await _flushReads();
  }

  Future<void> _flushReads() async {
    if (_closed || _flushingReads) return;
    _flushingReads = true;
    _readRetry?.cancel();
    try {
      for (final entry in _pendingReads.entries.toList()) {
        if (_closed) return;
        final conversation = entry.key;
        final cursor = entry.value;
        try {
          final account =
              (await SharedPreferences.getInstance()).getString('account_id');
          if (_closed) return;
          if (account != null &&
              cursor.userId != null &&
              account != cursor.userId) {
            _pendingReads.remove(conversation);
            continue;
          }
          await request(conversation, method: 'PUT', body: cursor.body);
          if (_pendingReads[conversation] == cursor) {
            _pendingReads.remove(conversation);
          }
        } catch (error) {
          if (_closed) return;
          if (error is CommunityException &&
              [400, 401, 403, 404].contains(error.statusCode)) {
            if (_pendingReads[conversation] == cursor) {
              _pendingReads.remove(conversation);
            }
            continue;
          }
        }
      }
    } finally {
      _flushingReads = false;
    }
    if (_closeDeadline != null && _pendingReads.isEmpty) {
      close();
    } else if (!_closed && _pendingReads.isNotEmpty) {
      _readRetry = Timer(const Duration(seconds: 2), _flushReads);
    }
  }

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
          .timeout(const Duration(seconds: 90));
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          method == 'PUT' &&
          path.endsWith('/read')) {
        _readUpdates.add(baseUrl);
      }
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
      throw CommunityException(message, statusCode: response.statusCode);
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
  const CommunityException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

String communityError(Object error) => error is CommunityException
    ? error.message
    : 'İşlem tamamlanamadı. Tekrar deneyin.';

abstract class PushMessaging {
  Future<void> prepare();
  Future<String?> getToken();
  Stream<String> get tokenChanges;
  Stream<void> get foregroundMessages;
}

class FirebasePushMessaging implements PushMessaging {
  @override
  Future<void> prepare() async {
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
    await messaging.setAutoInitEnabled(true);
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      throw const CommunityException('Telefon bildirim izni vermedi.');
    }
  }

  @override
  Future<String?> getToken() => FirebaseMessaging.instance.getToken();
  @override
  Stream<String> get tokenChanges => FirebaseMessaging.instance.onTokenRefresh;
  @override
  Stream<void> get foregroundMessages =>
      FirebaseMessaging.onMessage.map((_) {});
}

class CommunityPush {
  CommunityPush(this.api, this.onNotification, {PushMessaging? messaging})
      : _messaging = messaging ?? FirebasePushMessaging();

  final PushMessaging _messaging;

  final CommunityApi api;
  final void Function() onNotification;
  StreamSubscription<String>? _refresh;
  StreamSubscription<void>? _foreground;
  String? _token;

  Future<void> enable() async {
    await _messaging.prepare();
    final token = await _messaging.getToken();
    if (token == null) throw const CommunityException('Cihaz kaydedilemedi.');
    await _register(token);
    _refresh ??= _messaging.tokenChanges.listen((token) async {
      try {
        await _register(token);
      } catch (_) {
        // The notifications screen can retry registration.
      }
    });
    _foreground ??=
        _messaging.foregroundMessages.listen((_) => onNotification());
  }

  Future<void> restore() async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool('push_enabled') != true) return;
    try {
      await enable();
    } catch (_) {
      // The notification screen provides an explicit retry.
    }
  }

  Future<void> _register(String token) async {
    await api.request('push-devices', method: 'PUT', body: {'token': token});
    final preferences = await SharedPreferences.getInstance();
    final previous = _token ?? preferences.getString('push_token');
    _token = token;
    await preferences.setString('push_token', token);
    await preferences.setBool('push_enabled', true);
    if (previous != null && previous != token) {
      await api
          .request('push-devices', method: 'DELETE', body: {'token': previous});
    }
  }

  Future<void> close() async {
    await _refresh?.cancel();
    await _foreground?.cancel();
    // Leaving a page only stops its listeners. The device remains registered
    // for background delivery until the shared account session signs out.
  }
}
