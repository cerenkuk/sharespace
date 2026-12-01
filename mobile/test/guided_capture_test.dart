import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/guided_capture_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });
  testWidgets(
      'camera permission denial is explained and cancellation returns no photo',
      (tester) async {
    String? result = 'not returned';
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                    body: TextButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                            builder: (_) => GuidedCapturePage(
                                cameraFactory: () async =>
                                    throw CameraException(
                                        'CameraAccessDenied', 'denied'))));
                  },
                  child: const Text('Aç'),
                )))));
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kamera izni gerekli'), findsOneWidget);
    await tester.tap(find.text('Geri dön'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing delivery reference does not open the camera',
      (tester) async {
    var cameraOpened = false;
    await tester.pumpWidget(MaterialApp(
        home: GuidedCapturePage(
      referenceUrl: 'http://test/missing-photo',
      cameraFactory: () async {
        cameraOpened = true;
        throw CameraException('unexpected', 'unexpected');
      },
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Teslim fotoğrafı yüklenemedi'), findsOneWidget);
    expect(cameraOpened, isFalse);
    expect(tester.takeException(), isNull);
  });
}
