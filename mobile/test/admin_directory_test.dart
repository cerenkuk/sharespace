import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/community/admin_directory_page.dart';
import 'responsive_pages_test.dart' as fixtures;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token':'test','account_id':'me'}));
  testWidgets('listing directory filters inactive entries and searches owner names', (tester) async {
    final api = fixtures.LayoutCommunity(fixtures.LayoutAdminSession());
    await tester.pumpWidget(MaterialApp(home: AdminDirectoryPage(api: api, listings: true)));
    await tester.pumpAndSettle();
    expect(find.text('2 kayıt gösteriliyor'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pasif'));
    await tester.pumpAndSettle();
    expect(find.text('1 kayıt gösteriliyor'), findsOneWidget);
    expect(find.text('Pasif kamera'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('admin-directory-search')), 'EŞYA');
    await tester.pumpAndSettle();
    expect(find.text('Pasif kamera'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('admin-directory-search')), 'eşleşmeyen arama');
    await tester.pumpAndSettle();
    expect(find.text('Bu arama ve filtrelerde kayıt yok.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
}
