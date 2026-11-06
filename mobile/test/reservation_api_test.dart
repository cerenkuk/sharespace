import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/reservation_api.dart';

void main() {
  test('create sends local calendar dates and reads reservation ID', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final handled = server.first.then((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      expect(body['startDate'], '2026-12-10');
      expect(body['endDate'], '2026-12-12');
      request.response.statusCode = 201;
      request.response.write(jsonEncode({'id': 'reservation-1'}));
      await request.response.close();
    });
    try {
      final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
      expect(
          await api.create(
              itemId: 'item',
              renterId: 'renter',
              start: DateTime(2026, 12, 10),
              end: DateTime(2026, 12, 12)),
          'reservation-1');
      await handled;
    } finally {
      await server.close(force: true);
    }
  });

  test('conflict becomes a readable exception', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final handled = server.first.then((request) async {
      await request.drain<void>();
      request.response.statusCode = 409;
      await request.response.close();
    });
    try {
      final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
      await expectLater(
          api.create(
              itemId: 'item',
              renterId: 'renter',
              start: DateTime(2026, 12, 10),
              end: DateTime(2026, 12, 12)),
          throwsA(isA<ReservationApiException>()));
      await handled;
    } finally {
      await server.close(force: true);
    }
  });
}
