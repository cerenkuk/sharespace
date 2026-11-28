import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ReservationApi {
  ReservationApi({required this.baseUrl});
  final String baseUrl;

  Future<Map<String, dynamic>> getReservation(String id) async =>
      await _request('GET', '/api/reservations/$id') as Map<String, dynamic>;

  Future<Map<String, dynamic>> evidence(String id) async =>
      await _request('GET', '/api/demo/evidence/$id') as Map<String, dynamic>;

  Future<Map<String, dynamic>> compare(String id,
          {Map<String, dynamic>? regions}) async =>
      await _request('POST', '/api/demo/evidence/$id/compare',
          payload: regions,
          badRequestMessage:
              'Seçilen alan çok küçük veya geçersiz. Her iki fotoğrafta daha geniş bir eşya alanı seçin.',
          conflictMessage:
              'Fotoğraflar değişmiş. Karşılaştırmayı açıp eşya alanlarını tekrar seçin.',
          timeout: const Duration(seconds: 45)) as Map<String, dynamic>;

  Future<void> reportDamage(String id, String description) async {
    await _request('POST', '/api/demo/evidence/$id/damage',
        payload: {'description': description});
  }

  Future<void> uploadPhoto(String id, String purpose, String path) async {
    final client = http.Client();
    try {
      final request = http.MultipartRequest(
          'POST', Uri.parse('$baseUrl/api/demo/evidence/$id/photos/$purpose'));
      request.files.add(await http.MultipartFile.fromPath('file', path));
      final response =
          await client.send(request).timeout(const Duration(seconds: 30));
      await response.stream.drain<void>().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw const ReservationApiException(
            'Fotoğraf yüklenemedi. JPEG/PNG ve en fazla 10 MB olmalı; rezervasyon durumunu kontrol edin.');
      }
    } finally {
      client.close();
    }
  }

  Future<Map<String, dynamic>> issueToken(String id, String purpose) async =>
      (await _request('POST', '/api/demo/rentals/$id/tokens/$purpose'))
          as Map<String, dynamic>;

  Future<void> verifyToken(Map<String, dynamic> payload) async {
    await _request('POST', '/api/demo/rentals/verify', payload: payload);
  }

  Future<List<Map<String, dynamic>>> incoming() async =>
      (await _request('GET', '/api/demo/owner/reservations') as List)
          .cast<Map<String, dynamic>>();

  Future<void> decide(String id, bool approve) async {
    await _request('POST',
        '/api/demo/owner/reservations/$id/${approve ? 'Approve' : 'Reject'}');
  }

  Future<List<Map<String, dynamic>>> list(String renterId) async {
    final value = await _request('GET',
        '/api/reservations?renterId=${Uri.encodeQueryComponent(renterId)}');
    return (value as List).cast<Map<String, dynamic>>();
  }

  Future<void> cancel(String id) async {
    await _request('POST', '/api/reservations/$id/actions/Cancel');
  }

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? payload,
      String? badRequestMessage,
      String? conflictMessage,
      Duration timeout = const Duration(seconds: 15)}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      if (payload != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(payload));
      }
      final response = await request.close().timeout(timeout);
      final body =
          await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode == 409) {
        throw ReservationApiException(conflictMessage ??
            'Rezervasyonun durumu değişmiş. Listeyi yenileyin.');
      }
      if (response.statusCode == 400 && badRequestMessage != null) {
        throw ReservationApiException(badRequestMessage);
      }
      if (response.statusCode != 200) {
        throw const ReservationApiException(
            'İşlem tamamlanamadı. Tekrar deneyin.');
      }
      return jsonDecode(body);
    } finally {
      client.close(force: true);
    }
  }

  Future<String> create({
    required String itemId,
    required String renterId,
    required DateTime start,
    required DateTime end,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(
        Uri.parse('$baseUrl/api/reservations'),
      );
      request.headers.contentType = ContentType.json;
      String date(DateTime value) => value.toIso8601String().split('T').first;
      request.write(
        jsonEncode({
          'itemId': itemId,
          'renterId': renterId,
          'startDate': date(start),
          'endDate': date(end),
        }),
      );
      final response = await request.close().timeout(
            const Duration(seconds: 15),
          );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 409) {
        throw const ReservationApiException('Bu tarihlerde eşya müsait değil.');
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
  const ReservationApiException(this.message);
  final String message;
}
