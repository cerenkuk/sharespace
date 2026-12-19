import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_profile.dart';

class SessionExpiredException implements Exception {
  @override
  String toString() => 'Oturum süresi dolmuş.';
}

class ApiClient {
  ApiClient({String? baseUrl})
      : baseUrl = baseUrl ??
            '${const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:5125')}/api';
  final String baseUrl;
  String get serverBaseUrl => baseUrl.replaceFirst(RegExp(r'/api/?$'), '');
  Future<Map<String, String>> authorizationHeaders() async {
    final p = await SharedPreferences.getInstance();
    final token = p.getString('token');
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token'
    };
  }

  Future<void> _saveToken(String token, {String? userId}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('token', token);
    await preferences.remove('account_id');
    if (userId != null) await preferences.setString('account_id', userId);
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
    final preferences = await SharedPreferences.getInstance();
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
  }

  Future<bool> hasSession() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('token')?.isNotEmpty ?? false;
  }

  Future<void> register(String email, String password, String fullName) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(
            {'email': email, 'password': password, 'fullName': fullName}));
    if (r.statusCode != 200) throw Exception(_message(r));
    await _saveToken(jsonDecode(r.body)['token'],
        userId: jsonDecode(r.body)['userId'] as String?);
  }

  Future<void> login(String email, String password) async {
    final r = await http.post(Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}));
    if (r.statusCode != 200) throw Exception('E-posta veya şifre hatalı.');
    await _saveToken(jsonDecode(r.body)['token'],
        userId: jsonDecode(r.body)['userId'] as String?);
  }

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
    final r = await http
        .get(Uri.parse('$baseUrl/me'), headers: await authorizationHeaders())
        .timeout(const Duration(seconds: 90));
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
