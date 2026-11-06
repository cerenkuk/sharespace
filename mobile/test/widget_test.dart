// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sharespace_mobile/main.dart';

void main() {
  testWidgets('Reservation request requires date selection',
      (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ShareSpaceApp());

    // Verify that our counter starts at 0.
    expect(find.text('Tarih seçin'), findsOneWidget);

    // Tap the '+' icon and trigger a frame.
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);

    // Verify that our counter has incremented.
    expect(find.text('Rezervasyon talebi gönder'), findsOneWidget);
  });
}
