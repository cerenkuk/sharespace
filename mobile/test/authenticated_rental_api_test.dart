import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/reservation_api.dart';

void main() {
  setUp(() =>
      SharedPreferences.setMockInitialValues({'token': 'real-session-token'}));
  test('rental list authenticates without a client-selected renter id',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final handled = server.first.then((request) async {
      expect(request.uri.path, '/api/reservations');
      expect(request.uri.queryParameters, isEmpty);
      expect(
          request.headers.value('Authorization'), 'Bearer real-session-token');
      request.response.write('[]');
      await request.response.close();
    });
    try {
      final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
      expect(await api.list(), isEmpty);
      expect(api.mediaHeaders['Authorization'], 'Bearer real-session-token');
      await handled;
    } finally {
      await server.close(force: true);
    }
  });

  test('private evidence upload sends the session bearer', () async {
    final folder = await Directory.systemTemp.createTemp('sharespace-upload-');
    final photo =
        await File('${folder.path}/photo.png').writeAsBytes([137, 80, 78, 71]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final handled = server.first.then((request) async {
      expect(request.uri.path, '/api/evidence/rental/photos/Delivery');
      expect(
          request.headers.value('Authorization'), 'Bearer real-session-token');
      expect(request.headers.contentType?.mimeType, 'multipart/form-data');
      await request.drain<void>();
      request.response.write('{}');
      await request.response.close();
    });
    try {
      final api = ReservationApi(baseUrl: 'http://127.0.0.1:${server.port}');
      await api.uploadPhoto('rental', 'Delivery', photo.path);
      await handled;
    } finally {
      await server.close(force: true);
      await photo.delete();
      await folder.delete();
    }
  });
}
