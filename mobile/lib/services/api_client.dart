import 'dart:async';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_profile.dart';
import 'google_identity_client.dart';

class SessionExpiredException implements Exception {
  @override
  String toString() => 'Oturum süresi dolmuş.';
}

class ApiClient {
  ApiClient(
      {String? baseUrl,
      http.Client? client,
      Future<String> Function(String)? googleTokenProvider})
      : _client = client ?? http.Client(),
        _googleTokenProvider =
            googleTokenProvider ?? GoogleIdentityClient.token,
        baseUrl = baseUrl ??
            '${const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:5125')}/api';
  final String baseUrl;
  final http.Client _client;
  final Future<String> Function(String) _googleTokenProvider;
  static final Map<String, Future<void>> _refreshes = {};
  static int _authEpoch = 0;

  Map<String, dynamic>? _credentials(SharedPreferences p) {
    try {
      final raw = p.getString('session_credentials');
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> _storeCredentials(Map<String, dynamic> data) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('session_credentials', jsonEncode(data));
    await p.setString('token', data['token'] as String);
    if (data['userId'] != null) {
      await p.setString('account_id', data['userId'] as String);
    }
  }

  bool _expiresSoon(String? token) {
    try {
      final payload = jsonDecode(utf8.decode(
              base64Url.decode(base64Url.normalize(token!.split('.')[1]))))
          as Map<String, dynamic>;
      return (payload['exp'] as num) * 1000 <=
          DateTime.now().millisecondsSinceEpoch + 60000;
    } catch (_) {
      return false;
    }
  }

  Future<void> _renew({bool force = false}) async {
    final p = await SharedPreferences.getInstance();
    final data = _credentials(p);
    if (data?['refreshToken'] == null ||
        (!force && !_expiresSoon(data?['token'] as String?))) {
      return;
    }
    final existing = _refreshes[baseUrl];
    if (existing != null) return existing;
    final future = _performRefresh(data!['refreshToken'] as String);
    _refreshes[baseUrl] = future;
    try {
      await future;
    } finally {
      if (identical(_refreshes[baseUrl], future)) _refreshes.remove(baseUrl);
    }
  }

  Future<void> _performRefresh(String refreshToken) async {
    final epoch = _authEpoch;
    final response = await _client
        .post(Uri.parse('$baseUrl/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refreshToken': refreshToken}))
        .timeout(const Duration(seconds: 90));
    if (epoch != _authEpoch) throw SessionExpiredException();
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SessionExpiredException();
    }
    if (response.statusCode != 200) {
      throw Exception('Oturum şu anda yenilenemiyor. Tekrar dene.');
    }
    await _storeCredentials(jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> _authenticate(String path, Map<String, dynamic> body) async {
    final epoch = ++_authEpoch;
    final attempts = path == 'login' ? 2 : 1;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        final response = await _client
            .post(Uri.parse('$baseUrl/auth/$path'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode(body))
            .timeout(const Duration(seconds: 90));
        if ([502, 503, 504].contains(response.statusCode) &&
            attempt + 1 < attempts) {
          continue;
        }
        if (response.statusCode == 401) {
          throw Exception(path == 'google'
              ? 'Google kimliği doğrulanamadı. Tekrar dene.'
              : 'E-posta veya şifre hatalı.');
        }
        if (response.statusCode != 200) throw Exception(_message(response));
        if (epoch == _authEpoch) {
          await _storeCredentials(
              jsonDecode(response.body) as Map<String, dynamic>);
        }
        return;
      } on TimeoutException {
        if (attempt + 1 < attempts) continue;
        throw Exception('Sunucu yanıtı gecikti. Biraz bekleyip tekrar dene.');
      } on SocketException {
        if (attempt + 1 < attempts) continue;
        throw Exception(
            'Bağlantı kesildi. İnternetini kontrol edip tekrar dene.');
      } on http.ClientException {
        if (attempt + 1 < attempts) continue;
        throw Exception(
            'Bağlantı kesildi. İnternetini kontrol edip tekrar dene.');
      }
    }
  }

  String get serverBaseUrl => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');
  Future<String?> googleClientId() async {
    final response = await _client
        .get(Uri.parse('$baseUrl/auth/providers'))
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) {
      throw Exception('Giriş seçenekleri yüklenemedi.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return data['googleEnabled'] == true
        ? data['googleClientId'] as String?
        : null;
  }

  Future<void> signInWithGoogle() async {
    final id = await googleClientId();
    if (id == null) {
      throw Exception('Google giriş yapılandırması henüz tamamlanmadı.');
    }
    final token = await _googleTokenProvider(id);
    await _authenticate('google', {'idToken': token});
  }

  Future<void> linkGoogle(String currentPassword) async {
    final epoch = _authEpoch;
    final id = await googleClientId();
    if (id == null) {
      throw Exception('Google giriş yapılandırması henüz tamamlanmadı.');
    }
    final token = await _googleTokenProvider(id);
    if (epoch != _authEpoch) throw SessionExpiredException();
    final response = await _client
        .post(Uri.parse('$baseUrl/me/google'),
            headers: await authorizationHeaders(),
            body: jsonEncode(
                {'idToken': token, 'currentPassword': currentPassword}))
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) throw Exception(_message(response));
    if (epoch == _authEpoch) {
      await _storeCredentials(
          jsonDecode(response.body) as Map<String, dynamic>);
    }
  }

  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    final epoch = _authEpoch;
    final response = await _client
        .put(Uri.parse('$baseUrl/me/password'),
            headers: await authorizationHeaders(),
            body: jsonEncode({
              'currentPassword': currentPassword,
              'newPassword': newPassword
            }))
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) throw Exception(_message(response));
    if (epoch == _authEpoch) {
      await _storeCredentials(
          jsonDecode(response.body) as Map<String, dynamic>);
    }
  }

  Future<Map<String, String>> authorizationHeaders() async {
    await _renew();
    final p = await SharedPreferences.getInstance();
    final token = _credentials(p)?['token'] as String? ?? p.getString('token');
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token'
    };
  }

  Future<String?> accountId() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getString('account_id');
    if (saved != null) return saved;
    if (!await hasSession()) return null;
    final profile = await me();
    await preferences.setString('account_id', profile.id);
    return profile.id;
  }

  Future<void> clearSession() async {
    ++_authEpoch;
    final preferences = await SharedPreferences.getInstance();
    final refresh = _credentials(preferences)?['refreshToken'];
    if (refresh != null) {
      try {
        await _client
            .post(Uri.parse('$baseUrl/auth/logout'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'refreshToken': refresh}))
            .timeout(const Duration(seconds: 8));
      } catch (_) {/* Local logout is available offline. */}
    }
    await preferences.remove('session_credentials');
    final pushToken = preferences.getString('push_token');
    if (pushToken != null) {
      try {
        await http
            .delete(Uri.parse('$baseUrl/community/push-devices'),
                headers: await authorizationHeaders(),
                body: jsonEncode({'token': pushToken}))
            .timeout(const Duration(seconds: 8));
      } catch (_) {
        // Local sign-out remains available during a network outage.
      }
      if (Firebase.apps.isNotEmpty) {
        try {
          await FirebaseMessaging.instance.setAutoInitEnabled(false);
          await FirebaseMessaging.instance.deleteToken();
        } catch (_) {
          // The next explicit enable registers the current device again.
        }
      }
    }
    await preferences.remove('push_token');
    await preferences.remove('push_enabled');
    await preferences.remove('token');
    await preferences.remove('account_id');
    await GoogleIdentityClient.signOut();
  }

  Future<bool> hasSession() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('token')?.isNotEmpty ?? false;
  }

  Future<void> register(String email, String password, String fullName) =>
      _authenticate('register',
          {'email': email, 'password': password, 'fullName': fullName});

  Future<void> login(String email, String password) =>
      _authenticate('login', {'email': email, 'password': password});

  Future<String?> requestPasswordReset(String email) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim()}),
    );
    if (response.statusCode != 202) throw Exception(_message(response));
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return body['resetToken'] as String?;
  }

  Future<void> resetPassword(
      {required String email,
      required String token,
      required String newPassword}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/reset-password'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'token': token.trim(),
        'newPassword': newPassword
      }),
    );
    if (response.statusCode != 204) throw Exception(_message(response));
  }

  Future<UserProfile> me() async {
    var r = await _client
        .get(Uri.parse('$baseUrl/me'), headers: await authorizationHeaders())
        .timeout(const Duration(seconds: 90));
    if (r.statusCode == 401 &&
        _credentials(await SharedPreferences.getInstance())?['refreshToken'] !=
            null) {
      await _renew(force: true);
      r = await _client
          .get(Uri.parse('$baseUrl/me'), headers: await authorizationHeaders())
          .timeout(const Duration(seconds: 90));
    }
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw SessionExpiredException();
    }
    if (r.statusCode != 200) throw Exception('Sunucuya şu anda ulaşılamıyor.');
    final profile = UserProfile.fromJson(jsonDecode(r.body));
    await (await SharedPreferences.getInstance())
        .setString('account_id', profile.id);
    return profile;
  }

  Future<void> updateProfile(
      {required String fullName, String? phone, String? bio}) async {
    final r = await http.put(Uri.parse('$baseUrl/me'),
        headers: await authorizationHeaders(),
        body: jsonEncode({'fullName': fullName, 'phone': phone, 'bio': bio}));
    if (r.statusCode != 204) throw Exception(_message(r));
  }

  Future<String> uploadProfilePhoto(File file) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$baseUrl/me/photo'));
    final headers = await authorizationHeaders();
    request.headers.addAll(headers..remove('Content-Type'));
    final extension = file.path.toLowerCase().split('.').last;
    final subtype = extension == 'png'
        ? 'png'
        : extension == 'webp'
            ? 'webp'
            : 'jpeg';
    request.files.add(await http.MultipartFile.fromPath('file', file.path,
        contentType: MediaType('image', subtype)));
    final response = await http.Response.fromStream(await request.send());
    if (response.statusCode != 200) throw Exception(_message(response));
    return (jsonDecode(response.body) as Map<String, dynamic>)['photoUrl']
        .toString();
  }

  Future<void> removeProfilePhoto() async {
    final response = await http.delete(Uri.parse('$baseUrl/me/photo'),
        headers: await authorizationHeaders());
    if (response.statusCode != 204) throw Exception(_message(response));
  }

  String resolvePhotoUrl(String? photoUrl) {
    if (photoUrl == null || photoUrl.isEmpty) return '';
    return photoUrl.startsWith('http') ? photoUrl : '$serverBaseUrl$photoUrl';
  }

  Future<List<String>> favorites() async {
    final r = await http.get(Uri.parse('$baseUrl/favorites'),
        headers: await authorizationHeaders());
    if (r.statusCode != 200) throw Exception(_message(r));
    return (jsonDecode(r.body) as List)
        .map((x) => x['itemId'].toString())
        .toList();
  }

  Future<void> toggleFavorite(String itemId, bool add) async {
    final method = add ? http.post : http.delete;
    final r = await method(Uri.parse('$baseUrl/favorites/$itemId'),
        headers: await authorizationHeaders());
    if (r.statusCode >= 300) throw Exception(_message(r));
  }

  Future<List<dynamic>> rentalHistory() async {
    final r = await http.get(Uri.parse('$baseUrl/rental-history'),
        headers: await authorizationHeaders());
    if (r.statusCode != 200) throw Exception(_message(r));
    return jsonDecode(r.body);
  }

  String _message(http.Response r) {
    try {
      return jsonDecode(r.body)['message'] ??
          jsonDecode(r.body)['detail'] ??
          jsonDecode(r.body).toString();
    } catch (_) {
      return 'Sunucu hatası (${r.statusCode}).';
    }
  }
}
