import 'services/api_client.dart';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ReservationApi {
  ReservationApi(
      {required this.baseUrl,
      ApiClient? session,
      Future<Map<String, String>> Function()? headersProvider})
      : _headersProvider =
            headersProvider ?? (session ?? ApiClient()).authorizationHeaders;
  final Future<Map<String, String>> Function() _headersProvider;
  Map<String, String> mediaHeaders = {};
  Future<Map<String, String>> _headers() async {
    final headers = await _headersProvider();
    mediaHeaders = {
      if (headers['Authorization'] != null)
        'Authorization': headers['Authorization']!
    };
    return headers;
  }

  final String baseUrl;

  Future<Map<String, dynamic>> getReservation(String id) async =>
      await _request('GET', '/api/reservations/$id') as Map<String, dynamic>;

  Future<Map<String, dynamic>> evidence(String id) async =>
      await _request('GET', '/api/evidence/$id') as Map<String, dynamic>;

  Future<Map<String, dynamic>> compare(String id,
          {Map<String, dynamic>? regions}) async =>
      await _request('POST', '/api/evidence/$id/compare',
          payload: regions,
          badRequestMessage:
              'Seçilen alan çok küçük veya geçersiz. Her iki fotoğrafta daha geniş bir eşya alanı seçin.',
          conflictMessage:
              'Fotoğraflar değişmiş. Karşılaştırmayı açıp eşya alanlarını tekrar seçin.',
          timeout: const Duration(seconds: 120)) as Map<String, dynamic>;

  Future<void> reportDamage(String id, String description) async {
    await _request('POST', '/api/evidence/$id/damage',
        payload: {'description': description});
  }

  Future<void> uploadPhoto(String id, String purpose, String path) async {
    final client = http.Client();
    try {
      final request = http.MultipartRequest(
          'POST', Uri.parse('$baseUrl/api/evidence/$id/photos/$purpose'));
      request.headers.addAll((await _headers())..remove('Content-Type'));
      request.files.add(await http.MultipartFile.fromPath('file', path));
      final response =
          await client.send(request).timeout(const Duration(seconds: 120));
      await response.stream.drain<void>().timeout(const Duration(seconds: 90));
      if (response.statusCode != 200) {
        throw const ReservationApiException(
            'Fotoğraf yüklenemedi. JPEG/PNG ve en fazla 10 MB olmalı; rezervasyon durumunu kontrol edin.');
      }
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> issueToken(String id, String purpose) async =>
      (await _request('POST', '/api/rentals/$id/tokens/$purpose',
              notFoundMessage:
                  'Kiralama bulunamadı. Listeyi yenileyip doğru kaydı aç.',
              conflictMessage:
                  'Bu aşama tamamlanmış veya kiralamanın durumu değişmiş. Listeyi yenile.'))
          as Map<String, dynamic>;

  Future<void> verifyToken(Map<String, dynamic> payload) async {
    await _request('POST', '/api/rentals/verify',
        payload: payload,
        notFoundMessage:
            'Bu QR kodunun kaydı bulunamadı. Kiracıdan seçilen kiralama için yeni bir kod oluşturmasını iste.',
        conflictMessage:
            'Kod daha önce kullanılmış, süresi dolmuş veya işlem durumu değişmiş. Listeyi yenile; işlem tamamlanmamışsa yeni kod kullan.',
        badRequestMessage:
            'QR kodunun içeriği geçersiz. ShareSpace içinden oluşturulan güncel kodu okut.');
  }

  Future<List<Map<String, dynamic>>> incoming() async =>
      (await _request('GET', '/api/owner/reservations') as List)
          .cast<Map<String, dynamic>>();

  Future<void> decide(String id, bool approve) async {
    await _request('POST',
        '/api/owner/reservations/$id/${approve ? 'Approve' : 'Reject'}');
  }

  Future<List<Map<String, dynamic>>> list() async =>
      (await _request('GET', '/api/reservations') as List)
          .cast<Map<String, dynamic>>();

  Future<void> cancel(String id) async {
    await _request('POST', '/api/reservations/$id/actions/Cancel');
  }

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? payload,
      String? badRequestMessage,
      String? notFoundMessage,
      String? conflictMessage,
      Duration timeout = const Duration(seconds: 90)}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      (await _headers())
          .forEach((name, value) => request.headers.set(name, value));
      if (payload != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(payload));
      }
      final response = await request.close().timeout(timeout);
      final body =
          await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw ReservationApiException(
            'Bu işlem için oturumunuzu ve yetkinizi kontrol edin.',
            statusCode: response.statusCode);
      }
      if (response.statusCode == 409) {
        throw ReservationApiException(
            conflictMessage ??
                'Rezervasyonun durumu değişmiş. Listeyi yenileyin.',
            statusCode: 409);
      }
      if (response.statusCode == 404 && notFoundMessage != null) {
        throw ReservationApiException(notFoundMessage, statusCode: 404);
      }
      if (response.statusCode == 400 && badRequestMessage != null) {
        throw ReservationApiException(badRequestMessage, statusCode: 400);
      }
      if (response.statusCode != 200) {
        throw ReservationApiException('İşlem tamamlanamadı. Tekrar deneyin.',
            statusCode: response.statusCode);
      }
      return jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }

  Future<String> create({
    required String itemId,
    required DateTime start,
    required DateTime end,
    double? expectedDailyPrice,
    double? expectedDepositAmount,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(
        Uri.parse('$baseUrl/api/reservations'),
      );
      (await _headers())
          .forEach((name, value) => request.headers.set(name, value));
      request.headers.contentType = ContentType.json;
      String date(DateTime value) => value.toIso8601String().split('T').first;
      request.write(
        jsonEncode({
          'itemId': itemId,
          'startDate': date(start),
          'endDate': date(end),
          if (expectedDailyPrice != null)
            'expectedDailyPrice': expectedDailyPrice,
          if (expectedDepositAmount != null)
            'expectedDepositAmount': expectedDepositAmount,
        }),
      );
      final response = await request.close().timeout(
            const Duration(seconds: 90),
          );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 90));
      if (response.statusCode == 409) {
        String? message;
        try {
          message =
              (jsonDecode(body) as Map<String, dynamic>)['message'] as String?;
        } catch (_) {}
        throw ReservationApiException(
            message ?? 'Bu tarihlerde eşya müsait değil.');
      }
      if (response.statusCode != 201) {
        throw const ReservationApiException(
          'Rezervasyon oluşturulamadı. Bilgileri kontrol edin.',
        );
      }
      return (jsonDecode(body) as Map<String, dynamic>)['id'] as String;
    } finally {
      client.close(force: true);
    }
  }
}

class ReservationApiException implements Exception {
  const ReservationApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
}
