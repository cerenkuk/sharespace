import 'dart:convert';
import 'dart:io';

class ReservationApi {
  ReservationApi({required this.baseUrl});
  final String baseUrl;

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
