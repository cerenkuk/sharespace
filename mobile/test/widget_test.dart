import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sharespace_mobile/reservation_demo.dart';

void main() {
  testWidgets('Reservation request requires date selection',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ShareSpaceApp());
    await tester.pumpAndSettle();

    expect(find.text('Tarih seçin'), findsOneWidget);

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);

    expect(find.text('Rezervasyon talebi gönder'), findsOneWidget);
  });
}
