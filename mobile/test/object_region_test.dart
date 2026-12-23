import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/object_region_page.dart';

void main() {
  testWidgets('selection uses image coordinates and clamps reverse drags',
      (tester) async {
    Rect? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
      child: SizedBox(
          width: 400,
          height: 300,
          child: RegionSelectionCanvas(
            onChanged: (value) => selected = value,
            child: const ColoredBox(color: Colors.grey),
          )),
    ))));
    final origin = tester.getTopLeft(find.byType(RegionSelectionCanvas));
    final gesture = await tester.startGesture(origin + const Offset(300, 240));
    await gesture.moveTo(origin + const Offset(100, 60));
    await gesture.up();
    await tester.pump();
    expect(selected!.left, closeTo(0.25, 0.001));
    expect(selected!.top, closeTo(0.2, 0.001));
    expect(selected!.width, closeTo(0.5, 0.001));
    expect(selected!.height, closeTo(0.6, 0.001));
    final outside = await tester.startGesture(origin + const Offset(200, 150));
    await outside.moveTo(origin - const Offset(40, 30));
    await outside.up();
    expect(selected!.left, 0);
    expect(selected!.top, 0);
  });
}
