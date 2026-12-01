import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/photo_review_page.dart';

void main() {
  final photo = MemoryImage(base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg=='));
  Widget page() => MaterialApp(
      home: PhotoReviewPage(
          before: photo,
          after: photo,
          beforeDate: '28 Kas 2026',
          afterDate: '1 Ara 2026'));

  testWidgets('viewports move independently and reset together',
      (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    final viewers = tester
        .widgetList<InteractiveViewer>(find.byType(InteractiveViewer))
        .toList();
    expect(viewers.length, 2);
    final first = viewers[0].transformationController!;
    final second = viewers[1].transformationController!;
    await tester.tap(find.byTooltip('Teslim fotoğrafını büyüt'));
    await tester.pump();
    expect(first.value.getMaxScaleOnAxis(), closeTo(1.5, .001));
    expect(second.value.isIdentity(), isTrue);
    await tester.tap(find.text('Görünümü sıfırla'));
    await tester.pump();
    expect(first.value.isIdentity(), isTrue);
    expect(second.value.isIdentity(), isTrue);
    final target = find.byType(InteractiveViewer).last;
    await tester.tap(target);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(second.value.getMaxScaleOnAxis(), closeTo(2.5, .001));
    expect(first.value.isIdentity(), isTrue);
    await tester.tap(find.byTooltip('İade fotoğrafını küçült'));
    await tester.pump();
    expect(second.value.getMaxScaleOnAxis(), lessThan(2.5));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow screen retains both dates and can switch layout',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
        child: page()));
    await tester.pumpAndSettle();
    expect(find.text('Teslim'), findsOneWidget);
    expect(find.text('İade'), findsOneWidget);
    expect(find.text('28 Kas 2026'), findsOneWidget);
    await tester.tap(find.text('Alt alta göster'));
    await tester.pumpAndSettle();
    expect(find.text('Yan yana göster'), findsOneWidget);
    expect(find.text('1 Ara 2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
