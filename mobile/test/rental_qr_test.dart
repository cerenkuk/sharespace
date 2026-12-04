import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:sharespace_mobile/rental_qr_page.dart';
import 'package:sharespace_mobile/reservation_api.dart';

const rentalId = '00000000-0000-0000-0000-000000000001';
const verificationId = '00000000-0000-0000-0000-000000000010';
final fakeToken = List.filled(64, 'A').join();

class QrApi extends ReservationApi {
  QrApi() : super(baseUrl: 'http://test');
  String status = 'Approved';
  int issueCalls = 0, verifyCalls = 0, readCalls = 0;
  Object? issueError;
  bool invalidResponse = false;
  bool lostVerifyResponse = false;
  bool failReads = false;
  bool commitVerification = true;
  @override
  Future<Map<String, dynamic>> issueToken(String id, String purpose) async {
    issueCalls++;
    if (issueCalls == 1 && issueError != null) throw issueError!;
    return {
      'verificationId': verificationId,
      'token': invalidResponse ? 'invalid' : fakeToken,
      'purpose': purpose,
      'validForSeconds': 300.0,
    };
  }

  @override
  Future<Map<String, dynamic>> getReservation(String id) async {
    readCalls++;
    if (failReads) throw const SocketException('status unavailable');
    return {'status': status};
  }

  @override
  Future<void> verifyToken(Map<String, dynamic> payload) async {
    verifyCalls++;
    if (commitVerification) {
      status = payload['purpose'] == 0 ? 'Active' : 'Completed';
    }
    if (lostVerifyResponse) throw const SocketException('response lost');
  }
}

Future<void> openQr(WidgetTester tester, QrApi api,
    {String purpose = 'Delivery',
    bool scanOnly = false,
    Future<String?> Function()? scanCode,
    void Function(bool?)? onResult}) async {
  await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
              body: TextButton(
                  onPressed: () async {
                    final result = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                            builder: (_) => RentalQrPage(
                                reservationId: rentalId,
                                purpose: purpose,
                                scanOnly: scanOnly,
                                api: api,
                                scanCode: scanCode)));
                    onResult?.call(result);
                  },
                  child: const Text('QR aç'))))));
  await tester.tap(find.text('QR aç'));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(find.text(text), 250);
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> closeQr(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'unknown verification waits for read recovery without another POST',
      (tester) async {
    final api = QrApi()
      ..status = 'Active'
      ..lostVerifyResponse = true
      ..failReads = true;
    bool? result;
    try {
      await openQr(tester, api,
          purpose: 'Return',
          scanOnly: true,
          onResult: (value) => result = value,
          scanCode: () async => jsonEncode({
                'verificationId': verificationId,
                'reservationId': rentalId,
                'token': fakeToken,
                'purpose': 1
              }));
      await tapVisible(tester, 'Kamerayı aç ve okut');
      expect(find.text('Sonuç henüz doğrulanamadı'), findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Kamerayı aç ve okut'))
              .onPressed,
          isNull);
      api.failReads = false;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(api.verifyCalls, 1);
    } finally {
      await closeQr(tester);
    }
  });
  testWidgets(
      'manual state check enables retry only after uncommitted state is observed',
      (tester) async {
    final api = QrApi()
      ..status = 'Active'
      ..lostVerifyResponse = true
      ..failReads = true
      ..commitVerification = false;
    try {
      await openQr(tester, api,
          purpose: 'Return',
          scanOnly: true,
          scanCode: () async => jsonEncode({
                'verificationId': verificationId,
                'reservationId': rentalId,
                'token': fakeToken,
                'purpose': 1
              }));
      await tapVisible(tester, 'Kamerayı aç ve okut');
      api.failReads = false;
      await tapVisible(tester, 'İade durumunu kontrol et');
      expect(find.textContaining('Sunucuda henüz doğrulanmış kayıt görünmüyor'),
          findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Kamerayı aç ve okut'))
              .onPressed,
          isNotNull);
      expect(api.verifyCalls, 1);
    } finally {
      await closeQr(tester);
    }
  });
  for (final error in [
    const SocketException('offline'),
    TimeoutException('slow')
  ]) {
    testWidgets(
        'issue ${error.runtimeType} is explained and only retries on tap',
        (tester) async {
      final api = QrApi()..issueError = error;
      try {
        await openQr(tester, api);
        expect(
            find.textContaining(error is TimeoutException
                ? 'yanıtı gecikti'
                : 'bağlantı kurulamadı'),
            findsOneWidget);
        expect(api.issueCalls, 1);
        await tapVisible(tester, 'QR kodunu oluştur');
        expect(api.issueCalls, 2);
        expect(find.byType(QrImageView), findsOneWidget);
      } finally {
        await closeQr(tester);
      }
    });
  }
  testWidgets('invalid server data is not mislabeled as a connection failure',
      (tester) async {
    try {
      await openQr(tester, QrApi()..invalidResponse = true);
      expect(find.textContaining('QR bilgileri okunamadı'), findsOneWidget);
      expect(find.textContaining('bağlantı kurulamadı'), findsNothing);
      expect(find.byType(QrImageView), findsNothing);
    } finally {
      await closeQr(tester);
    }
  });
  testWidgets(
      'renter detects owner confirmation without issuing or verifying again',
      (tester) async {
    final api = QrApi();
    bool? result;
    try {
      await openQr(tester, api, onResult: (value) => result = value);
      api.status = 'Active';
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.byType(RentalQrPage), findsNothing);
      expect(api.issueCalls, 1);
      expect(api.verifyCalls, 0);
      final reads = api.readCalls;
      await tester.pump(const Duration(seconds: 6));
      expect(api.readCalls, reads);
    } finally {
      await closeQr(tester);
    }
  });
  testWidgets('lost verification response reconciles committed return once',
      (tester) async {
    final api = QrApi()
      ..status = 'Active'
      ..lostVerifyResponse = true;
    bool? result;
    try {
      await openQr(tester, api,
          purpose: 'Return',
          scanOnly: true,
          onResult: (value) => result = value,
          scanCode: () async => jsonEncode({
                'verificationId': verificationId,
                'reservationId': rentalId,
                'token': fakeToken,
                'purpose': 1
              }));
      await tapVisible(tester, 'Kamerayı aç ve okut');
      expect(result, isTrue);
      expect(api.verifyCalls, 1);
      expect(api.issueCalls, 0);
      expect(api.readCalls, 1);
    } finally {
      await closeQr(tester);
    }
  });
  testWidgets(
      'cancelled scan leaves the button usable and performs no verification',
      (tester) async {
    final api = QrApi();
    try {
      await openQr(tester, api, scanOnly: true, scanCode: () async => null);
      await tapVisible(tester, 'Kamerayı aç ve okut');
      expect(api.verifyCalls, 0);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Kamerayı aç ve okut'))
              .onPressed,
          isNotNull);
      expect(find.text('İşlem tamamlanamadı'), findsNothing);
    } finally {
      await closeQr(tester);
    }
  });
  testWidgets('wrong operation is rejected before any server mutation',
      (tester) async {
    final api = QrApi();
    try {
      await openQr(tester, api,
          scanOnly: true,
          scanCode: () async => jsonEncode({
                'verificationId': verificationId,
                'reservationId': rentalId,
                'token': fakeToken,
                'purpose': 1
              }));
      await tapVisible(tester, 'Kamerayı aç ve okut');
      expect(
          find.textContaining('Bu kod seçilen rezervasyona'), findsOneWidget);
      expect(api.verifyCalls, 0);
      expect(api.readCalls, 0);
    } finally {
      await closeQr(tester);
    }
  });
}
