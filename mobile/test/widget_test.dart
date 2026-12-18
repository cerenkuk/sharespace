import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sharespace_mobile/create_reservation_page.dart';

void main() {
  testWidgets('Reservation request requires date selection',
      (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: CreateReservationPage(itemId: "item", itemName: "Eşya")));
    await tester.pumpAndSettle();

    expect(find.text('Tarih seçin'), findsOneWidget);

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);

    expect(find.text('Rezervasyon talebi gönder'), findsOneWidget);
  });
}
