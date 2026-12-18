import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sharespace_app/main.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ShareSpace giriş ekranı açılır', (WidgetTester tester) async {
    await tester.pumpWidget(const ShareSpaceApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Başlayalım'), findsOneWidget);
    await tester.tap(find.text('Başlayalım'));
    await tester.pump();

    expect(find.text('ShareSpace'), findsOneWidget);
    expect(find.text('Hesabına giriş yap'), findsOneWidget);
    expect(find.text('E-posta'), findsOneWidget);
    expect(find.text('Şifre (en az 8 karakter)'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
  });

  testWidgets('Kayıt olma modu açılıp kapanır', (WidgetTester tester) async {
    await tester.pumpWidget(const ShareSpaceApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('Başlayalım'));
    await tester.pump();

    await tester.tap(find.text('Hesap oluştur'));
    await tester.pump();

    expect(find.text('Yeni hesap oluştur'), findsOneWidget);
    expect(find.text('Ad soyad'), findsOneWidget);
    expect(find.text('Kayıt ol'), findsOneWidget);

    await tester.tap(find.text('Zaten hesabım var'));
    await tester.pump();

    expect(find.text('Hesabına giriş yap'), findsOneWidget);
    expect(find.text('Ad soyad'), findsNothing);
  });
}
