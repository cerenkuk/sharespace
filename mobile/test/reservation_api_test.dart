import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/reservation_api.dart';

void main() {
  setUp(
      () => SharedPreferences.setMockInitialValues({"token": "renter-token"}));
  for (final status in [404, 409]) {
    test('QR verification explains HTTP $status without a generic failure',
        () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final handled = server.first.then((request) async {
        expect(request.uri.path, '/api/rentals/verify');
        await request.drain<void>();
        request.response.statusCode = status;
        await request.response.close();
      });
      try {
        final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
        await expectLater(
            api.verifyToken({'purpose': 0}),
            throwsA(isA<ReservationApiException>()
                .having((error) => error.statusCode, 'HTTP status', status)
                .having(
                    (error) => error.message,
                    'actionable message',
                    contains(status == 404
                        ? 'kaydı bulunamadı'
                        : 'süresi dolmuş'))));
        await handled;
      } finally {
        await server.close(force: true);
      }
    });
  }
  test('compare sends both regions and binds them to photo IDs', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final payload = {
      'beforePhotoId': 'before',
      'afterPhotoId': 'after',
      'before': {'x': 0.2, 'y': 0.1, 'width': 0.5, 'height': 0.7},
      'after': {'x': 0.3, 'y': 0.2, 'width': 0.5, 'height': 0.7},
    };
    final handled = server.first.then((request) async {
      expect(request.uri.path, '/api/evidence/rental/compare');
      expect(jsonDecode(await utf8.decoder.bind(request).join()), payload);
      request.response
          .write(jsonEncode({'status': 'review_required', 'boxes': []}));
      await request.response.close();
    });
    try {
      final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
      expect((await api.compare('rental', regions: payload))['status'],
          'review_required');
      await handled;
    } finally {
      await server.close(force: true);
    }
  });
  test('create sends local calendar dates and reads reservation ID', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final handled = server.first.then((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      expect(request.headers.value('Authorization'), 'Bearer renter-token');
      expect(body.containsKey('renterId'), isFalse);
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
              start: DateTime(2026, 12, 10),
              end: DateTime(2026, 12, 12)),
          throwsA(isA<ReservationApiException>()));
      await handled;
    } finally {
      await server.close(force: true);
    }
  });
}
