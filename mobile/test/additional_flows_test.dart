import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/services/item_draft_store.dart';
import 'package:sharespace_mobile/services/device_bridge.dart';
import 'package:sharespace_mobile/create_item_page.dart';
import 'package:sharespace_mobile/create_reservation_page.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/availability.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/notification_preferences_page.dart';
import 'phone_revision_test.dart' as fixtures;

class QuoteApi extends ReservationApi {
  QuoteApi() : super(baseUrl: 'https://test');
  bool created = false;
  double? daily, deposit;
  @override
  Future<String> create(
      {required String itemId,
      required DateTime start,
      required DateTime end,
      double? expectedDailyPrice,
      double? expectedDepositAmount}) async {
    created = true;
    daily = expectedDailyPrice;
    deposit = expectedDepositAmount;
    return 'rental';
  }

  @override
  Future<List<Map<String, dynamic>>> list() async => [];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'token': 'test'}));
  test('drafts are per account and photo copies survive cache-file removal',
      () async {
    final root =
        await Directory.systemTemp.createTemp('sharespace-draft-test-');
    addTearDown(() async {
      if (!root.absolute.path.startsWith(
          '${Directory.systemTemp.absolute.path}${Platform.pathSeparator}sharespace-draft-test-')) {
        throw StateError('Unexpected temporary directory');
      }
      await root.delete(recursive: true);
    });
    final original = File('${root.path}/original.jpg');
    await original.writeAsBytes([1, 2, 3]);
    final alice = ItemDraftStore('alice', directory: () async => root.path);
    final bob = ItemDraftStore('bob', directory: () async => root.path);
    final copies = await alice.copyPhotos([original.path]);
    await alice.save({'title': 'Matkap', 'photos': copies});
    await bob.save({'title': 'Bisiklet'});
    await original.delete();
    expect(await File(copies.single).readAsBytes(), [1, 2, 3]);
    expect((await alice.load())!['title'], 'Matkap');
    expect((await bob.load())!['title'], 'Bisiklet');
    await alice.clear();
    expect(await alice.load(), isNull);
    expect((await bob.load())!['title'], 'Bisiklet');
  });
  testWidgets('listing form autosaves text and restores it on reopening',
      (tester) async {
    final store = ItemDraftStore('renter');
    final api = ItemApi(
        session: fixtures.RevisionSession(),
        client: MockClient((r) async => fixtures.reply([
              {'id': 'c', 'name': 'Elektronik', 'slug': 'elektronik'}
            ])));
    await tester.pumpWidget(
        MaterialApp(home: CreateItemPage(api: api, draftStore: store)));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextField).first, 'Kaybolmayan ilan taslağı');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect((await store.load())!['title'], 'Kaybolmayan ilan taslağı');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
        MaterialApp(home: CreateItemPage(api: api, draftStore: store)));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Kaybolmayan ilan taslağı');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
      'preferences send category values without changing in-app records',
      (tester) async {
    Map<String, dynamic> saved = {
      'messages': true,
      'rentals': true,
      'reminders': true
    };
    final api = CommunityApi(client: MockClient((r) async {
      if (r.method == 'PUT') {
        saved = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response('', 204);
      }
      return fixtures.reply(saved);
    }));
    await tester
        .pumpWidget(MaterialApp(home: NotificationPreferencesPage(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yeni mesajlar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tercihleri kaydet'));
    await tester.pumpAndSettle();
    expect(saved, {'messages': false, 'rentals': true, 'reminders': true});
    expect(find.text('Bildirim tercihleri kaydedildi.'), findsOneWidget);
    api.close();
  });
  testWidgets(
      'booking waits for summary confirmation and sends the quoted amounts',
      (tester) async {
    final api = QuoteApi();
    final items = ItemApi(
        client: MockClient((r) async => fixtures.reply(fixtures.listing())));
    final today = istanbulToday();
    await tester.pumpWidget(MaterialApp(
        home: CreateReservationPage(
            itemId: 'item',
            itemName: 'Eşya',
            api: api,
            itemApi: items,
            initialDates: DateTimeRange(
                start: today.add(const Duration(days: 1)),
                end: today.add(const Duration(days: 3))))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rezervasyon talebi gönder'));
    await tester.pumpAndSettle();
    expect(api.created, isFalse);
    expect(find.text('Toplam kiralama bedeli: 600.00 ₺'), findsOneWidget);
    expect(find.text('Depozito: 250.00 ₺'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(api.created, isFalse);
    await tester.tap(find.text('Rezervasyon talebi gönder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Talebi gönder'));
    await tester.pumpAndSettle();
    expect(api.created, isTrue);
    expect(api.daily, 200);
    expect(api.deposit, 250);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('sharing supplies the listing link to the device share sheet',
      (tester) async {
    Object? sent;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceBridge.channel, (call) async {
      sent = call.arguments;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(DeviceBridge.channel, null));
    await DeviceBridge.shareListing('Matkap',
        'https://sharespace-integration-api.onrender.com/ilan/12345678-1234-1234-1234-123456789012');
    expect(sent, {
      'title': 'Matkap',
      'url':
          'https://sharespace-integration-api.onrender.com/ilan/12345678-1234-1234-1234-123456789012'
    });
    expect(
        listingIdFromLink(
            'sharespace://ilan/12345678-1234-1234-1234-123456789012'),
        '12345678-1234-1234-1234-123456789012');
    expect(
        listingIdFromLink(
            'https://evil.test/ilan/12345678-1234-1234-1234-123456789012'),
        isNull);
  });
}
