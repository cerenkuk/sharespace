import 'dart:convert';
import 'package:sharespace_mobile/community/admin_directory_page.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sharespace_mobile/design/space_design.dart';
import 'package:sharespace_mobile/services/api_client.dart';
import 'package:sharespace_mobile/models/user_profile.dart';
import 'package:sharespace_mobile/item_api.dart';
import 'package:sharespace_mobile/reservation_api.dart';
import 'package:sharespace_mobile/screens/auth_screen.dart';
import 'package:sharespace_mobile/screens/welcome_screen.dart';
import 'package:sharespace_mobile/screens/password_reset_screen.dart';
import 'package:sharespace_mobile/screens/change_password_page.dart';
import 'package:sharespace_mobile/screens/home_screen.dart';
import 'package:sharespace_mobile/screens/user_pages.dart';
import 'package:sharespace_mobile/create_item_page.dart';
import 'package:sharespace_mobile/my_items_page.dart';
import 'package:sharespace_mobile/item_explore_page.dart';
import 'package:sharespace_mobile/item_detail_page.dart';
import 'package:sharespace_mobile/ai_assistant_page.dart';
import 'package:sharespace_mobile/create_reservation_page.dart';
import 'package:sharespace_mobile/reservation_list_page.dart';
import 'package:sharespace_mobile/incoming_requests_page.dart';
import 'package:sharespace_mobile/rental_detail_page.dart';
import 'package:sharespace_mobile/rental_evidence_page.dart';
import 'package:sharespace_mobile/rental_qr_page.dart';
import 'package:sharespace_mobile/guided_capture_page.dart';
import 'package:sharespace_mobile/photo_review_page.dart';
import 'package:sharespace_mobile/object_region_page.dart';
import 'package:sharespace_mobile/location_picker_page.dart';
import 'package:sharespace_mobile/services/approximate_location.dart';
import 'package:sharespace_mobile/test_payment_page.dart';
import 'package:sharespace_mobile/community/community_api.dart';
import 'package:sharespace_mobile/community/community_pages.dart';
import 'package:sharespace_mobile/community/community_chat.dart';
import 'package:sharespace_mobile/community/notification_page.dart';
import 'package:sharespace_mobile/community/notification_preferences_page.dart';
import 'package:sharespace_mobile/community/admin_analytics_page.dart';
import 'package:sharespace_mobile/community/admin_test_payments_page.dart';

const longTitle =
    'Profesyonel fotoğraf makinesi ve uzun başlıklı aksesuar seti';
const longName = 'Çok Uzun İsimli ShareSpace Kullanıcısı';
const longText =
    'Eşyanın durumu ve teslim ayrıntıları hakkında uzun bir açıklama. '
    'Fotoğraflar, güven puanı ve kiralama koşulları burada incelenebilir.';
final layoutPhoto =
    MemoryImage(File('../demo/images/camera.jpg').readAsBytesSync());
Map<String, dynamic> listing() => {
      'id': 'item',
      'ownerId': 'owner',
      'categoryId': 'c',
      'categoryName': 'Elektronik & Projeksiyon ve aksesuarlar',
      'title': longTitle,
      'description': longText,
      'dailyPrice': 1250.50,
      'depositAmount': 12500,
      'condition': 'Çok İyi',
      'city': 'Erzurum',
      'district': 'Yakutiye',
      'latitude': 39.91,
      'longitude': 41.27,
      'isActive': true,
      'canReserve': true,
      'images': [],
      'unavailableRanges': [
        {'startDate': '2027-01-03', 'endDate': '2027-01-09', 'reason': 'Dolu'}
      ]
    };
Map<String, dynamic> rental([String status = 'Approved']) => {
      'id': '11111111-1111-4111-8111-111111111111',
      'itemId': 'item',
      'renterId': 'me',
      'itemTitle': longTitle,
      'status': status,
      'isRenter': true,
      'startDate': '2027-09-01',
      'endDate': '2027-09-09',
      'agreedDailyPrice': 1250.50,
      'agreedDepositAmount': 12500,
      'totalPrice': 11254.5
    };
Map<String, dynamic> payment() => {
      'id': 'payment',
      'reservationId': '11111111-1111-4111-8111-111111111111',
      'status': 'Succeeded',
      'totalAmount': 23754.5,
      'createdAtUtc': '2026-12-22T12:00:00Z'
    };

http.Response reply(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});
Future<http.Response> respond(http.Request r) async {
  final p = r.url.path;
  if (p.endsWith('/ai-search')) {
    return reply({
      'summaryExplanation': longText,
      'recommendedItems': [listing()]
    });
  }
  if (r.method == 'PUT') return http.Response('', 204);
  if (p.endsWith('/auth/providers')) {
    return reply({'googleEnabled': true, 'googleClientId': 'public-client'});
  }
  if (p.endsWith('/categories')) {
    return reply([
      {
        'id': 'c',
        'name': 'Elektronik & Projeksiyon ve aksesuarlar',
        'slug': 'elektronik'
      }
    ]);
  }
  if (p.endsWith('/favorites')) return reply(['item']);
  if (p.endsWith('/rental-history')) return reply([rental('Completed')]);
  if (p.endsWith('/me') && !p.contains('/community/')) {
    return reply({
      'id': 'me',
      'email': 'very.long.email.address@example.invalid',
      'fullName': longName,
      'phone': '+905551234567',
      'bio': longText,
      'roles': ['User'],
      'googleLinked': false
    });
  }
  if (p.endsWith('/community/me')) {
    return reply({'id': 'me', 'name': longName, 'isAdmin': true});
  }
  if (p.endsWith('/notifications/unread')) {
    return reply({'total': 12, 'messages': 8});
  }
  if (p.endsWith('/notification-preferences')) {
    return reply({'messages': true, 'rentals': true, 'reminders': true});
  }
  if (p.endsWith('/notifications')) {
    return reply([
      {
        'id': 'n',
        'title': longTitle,
        'body': longText,
        'createdAt': '2026-12-22T12:00:00Z'
      }
    ]);
  }
  if (p.endsWith('/reviews/eligible')) {
    return reply([
      {
        'id': '11111111-1111-4111-8111-111111111111',
        'itemName': longTitle,
        'endDate': '2027-09-09'
      }
    ]);
  }
  if (p.endsWith('/reviews')) {
    if (p.contains('/items/')) {
      return reply({
        'count': 1,
        'averageStars': 4.5,
        'reviews': [
          {'authorName': longName, 'stars': 5, 'comment': longText}
        ],
        'hasMore': false
      });
    }
    return reply([
      {'id': 'review', 'authorId': 'peer', 'stars': 5, 'comment': longText}
    ]);
  }
  if (p.endsWith('/trust')) {
    return reply({
      'score': 85,
      'name': longName,
      'completedRentals': 123,
      'minimumCompleted': 3,
      'label': 'Güvenilir kullanıcı',
      'inputs': {
        'onTime': 10,
        'returns': 12,
        'completed': 12,
        'averageStars': 4.5,
        'cancelled': 1,
        'disputed': 0,
        'verified': 24
      },
      'weights': {
        'minimumCompleted': 3,
        'onTime': 25,
        'completed': 20,
        'reviews': 25,
        'incidentFree': 15,
        'verified': 15
      }
    });
  }
  if (p.endsWith('/sustainability')) {
    return reply(
        {'completedRentals': 123, 'reusedItems': 45, 'methodology': longText});
  }
  if (p.endsWith('/complaint-targets')) {
    return reply({
      'listings': [
        {'id': 'item', 'name': longTitle}
      ],
      'users': [
        {'id': 'peer', 'name': longName}
      ],
      'rentals': [
        {'id': '11111111-1111-4111-8111-111111111111', 'name': longTitle}
      ]
    });
  }
  if (p.endsWith('/complaints')) {
    return reply([
      {
        'id': 'complaint',
        'description': longText,
        'targetType': 'listing',
        'targetId': 'item',
        'reporterId': 'me',
        'status': 'open',
        'resolution': ''
      }
    ]);
  }
  if (p.endsWith('/admin')) {
    return reply({
      'popularListings': [
        {'itemId': 'item', 'name': longTitle, 'count': 1234}
      ],
      'categoryDistribution': [
        {'name': 'Elektronik & Projeksiyon', 'count': 3000},
        {'name': 'Ev & Etkinlik', 'count': 2000},
        {'name': 'Kamp & Outdoor', 'count': 1500},
        {'name': 'Fotoğraf & Kamera', 'count': 800},
        {'name': 'Spor & Hobi', 'count': 300},
        {'name': 'El Aletleri & Tamirat', 'count': 54},
      ],
      'cityDistribution': [
        {
          'city': 'ankara',
          'count': 3000,
          'activeCount': 2800,
          'inactiveCount': 200
        },
        {
          'city': 'istanbul',
          'count': 2500,
          'activeCount': 2200,
          'inactiveCount': 300
        },
        {
          'city': 'erzurum',
          'count': 2154,
          'activeCount': 2000,
          'inactiveCount': 154
        },
      ],
      'stats': {
        'users': 12345,
        'listings': 7654,
        'rentals': 3456,
        'completedRentals': 2345,
        'openComplaints': 4,
        'activeListings': 7000,
        'inactiveListings': 654,
        'rentalStatuses': [
          {'status': 'Completed', 'count': 2345}
        ]
      },
      'users': [
        {'id': 'me', 'name': longName, 'isAdmin': true},
        {'id': 'owner', 'name': 'Eşya Sahibi', 'isAdmin': false}
      ],
      'listings': [
        {'id': 'item', 'name': longTitle, 'ownerId': 'owner', 'isActive': true, 'removed': false},
        {'id': 'inactive-item', 'name': 'Pasif kamera', 'ownerId': 'owner', 'isActive': false, 'removed': false}
      ],
      'complaints': [
        {
          'id': 'complaint',
          'description': longText,
          'targetType': 'listing',
          'targetId': 'item',
          'reporterId': 'me',
          'status': 'open',
          'resolution': ''
        }
      ]
    });
  }
  if (p.endsWith('/analytics')) {
    return reply({
      'series': [
        {
          'date': '2026-12-22',
          'users': 12345,
          'listings': 12345,
          'rentals': 12345,
          'testPaymentCount': 12345,
          'testPaidAmount': 9876543.21,
          'testRefundedAmount': 123456.78
        }
      ]
    });
  }
  if (p.endsWith('/admin/test-payments')) {
    return reply({
      'totalCount': 100,
      'successfulCount': 80,
      'failedCount': 10,
      'refundedCount': 10,
      'testPaidAmount': 9876543.21,
      'testRefundedAmount': 123456.78,
      'hasMore': true,
      'payments': [
        {'title': longTitle, 'payment': payment()}
      ]
    });
  }
  if (p.endsWith('/test-payments')) {
    return reply({
      'title': longTitle,
      'rentalAmount': 11254.5,
      'depositAmount': 12500,
      'totalAmount': 23754.5,
      'canPay': true,
      'canRefund': false,
      'payments': [payment()]
    });
  }
  if (p.endsWith('/people')) {
    return reply([
      {'id': 'peer', 'name': longName}
    ]);
  }
  if (p.endsWith('/conversations')) {
    return reply([
      {
        'id': 'chat',
        'peerName': longName,
        'unreadCount': 99,
        'lastMessage': {
          'body': longText,
          'senderId': 'peer',
          'createdAt': '2026-12-22T12:00:00Z'
        }
      }
    ]);
  }
  if (p.contains('/messages')) {
    return reply([
      {
        'id': 'm',
        'senderId': 'peer',
        'body': longText,
        'createdAt': '2026-12-22T12:00:00Z'
      }
    ]);
  }
  if (p.endsWith('/items') || p.endsWith('/items/mine')) {
    return reply([
      listing(),
      {...listing(), 'id': 'second', 'title': 'İkinci örnek ilan'}
    ]);
  }
  if (p.contains('/items/')) return reply(listing());
  throw StateError('Unhandled fixture: $p');
}

class LayoutCommunity extends CommunityApi {
  LayoutCommunity(ApiClient session)
      : super(session: session, client: MockClient(respond));
  @override
  Future<WebSocket> connect() async =>
      throw const SocketException('layout test offline');
}

class LayoutSession extends ApiClient {
  LayoutSession()
      : super(baseUrl: 'https://layout.test/api', client: MockClient(respond));
  @override
  Future<List<String>> favorites() async => ['item'];
  @override
  Future<List<dynamic>> rentalHistory() async => [rental('Completed')];
}

class LayoutAdminSession extends LayoutSession {
  @override
  Future<UserProfile> me() async => const UserProfile(
      id: 'me',
      email: 'admin@example.invalid',
      fullName: longName,
      roles: ['User', 'Admin']);
}

class LayoutRentals extends ReservationApi {
  LayoutRentals() : super(baseUrl: 'https://layout.test');
  @override
  Future<Map<String, dynamic>> getReservation(String id) async => rental();
  @override
  Future<List<Map<String, dynamic>>> list() async =>
      [rental(), rental('Completed')];
  @override
  Future<List<Map<String, dynamic>>> incoming() async => [
        {...rental('Pending'), 'isRenter': false}
      ];
  @override
  Future<Map<String, dynamic>> evidence(String id) async => {
        'photos': [],
        'reports': [
          {'description': longText, 'createdAtUtc': '2026-12-22T12:00:00Z'}
        ]
      };
  @override
  Future<Map<String, dynamic>> issueToken(String id, String purpose) async => {
        'verificationId': '11111111-1111-4111-8111-111111111112',
        'reservationId': id,
        'purpose': purpose,
        'token': 'a'.padRight(64, 'a'),
        'validForSeconds': 180
      };
}

class LayoutCamera extends CameraController {
  LayoutCamera()
      : super(
            const CameraDescription(
                name: 'layout-camera',
                lensDirection: CameraLensDirection.back,
                sensorOrientation: 90),
            ResolutionPreset.medium) {
    value =
        value.copyWith(isInitialized: true, previewSize: const Size(1280, 720));
  }
  @override
  Future<void> initialize() async {}
  @override
  Future<void> lockCaptureOrientation([DeviceOrientation? orientation]) async {}
  @override
  Widget buildPreview() => Image(image: layoutPhoto, fit: BoxFit.cover);
}

typedef LayoutCase = ({String name, Size size, double scale, double keyboard});
const layouts = <LayoutCase>[
  (name: 'phone', size: Size(320, 740), scale: 1, keyboard: 0),
  (name: 'phone-large-text', size: Size(390, 844), scale: 1.4, keyboard: 0),
  (name: 'tablet-portrait', size: Size(800, 1280), scale: 1.4, keyboard: 0),
  (name: 'tablet-compact', size: Size(600, 960), scale: 1.4, keyboard: 0),
  (name: 'tablet-keyboard', size: Size(800, 1280), scale: 1.4, keyboard: 420),
  (name: 'tablet-landscape', size: Size(1280, 800), scale: 1.4, keyboard: 0),
  (name: 'phone-landscape', size: Size(740, 360), scale: 1.4, keyboard: 0),
  (name: 'phone-accessibility', size: Size(320, 740), scale: 2, keyboard: 0),
  (name: 'phone-keyboard', size: Size(390, 844), scale: 1.4, keyboard: 300),
];

void main() {
  setUpAll(() async {
    WidgetController.hitTestWarningShouldBeFatal = true;
    for (final family in ['sans-serif', 'Roboto']) {
      final loader = FontLoader(family);
      for (final weight in ['regular', 'bold']) {
        loader.addFont(File('test/assets/roboto-$weight.ttf')
            .readAsBytes()
            .then(ByteData.sublistView));
      }
      await loader.load();
    }
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  tearDownAll(() => WidgetController.hitTestWarningShouldBeFatal = false);
  for (final layout in layouts) {
    for (final page in [
      'welcome',
      'login',
      'register',
      'password-reset',
      'change-password',
      'home',
      'drawer',
      'favorites',
      'profile',
      'edit-profile',
      'google-link',
      'settings',
      'categories',
      'legacy-listings',
      'history',
      'explore',
      'filters',
      'map',
      'map-selected',
      'location-picker',
      'listing-detail',
      'create-listing',
      'my-listings',
      'edit-listing',
      'assistant',
      'assistant-results',
      'create-reservation',
      'calendar',
      'rentals',
      'incoming',
      'rental-detail',
      'evidence',
      'qr',
      'camera-denied',
      'camera-preview',
      'photo-review',
      'object-region-error',
      'object-region',
      'payment',
      'community',
      'reviews',
      'review-form',
      'trust',
      'complaints',
      'complaint-form',
      'sustainability',
      'admin',
      'admin-home',
      'admin-drawer',
      'admin-listings',
      'admin-users',
      'admin-charts',
      'admin-payments',
      'notifications',
      'notification-preferences',
      'conversations',
      'chat'
    ]) {
      testWidgets('$page / ${layout.name}', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        final theme = spaceTheme();
        debugDefaultTargetPlatformOverride = null;
        SharedPreferences.setMockInitialValues(
            {'token': 'layout-token', 'account_id': 'me'});
        final errors = <String>[];
        final handler = FlutterError.onError!;
        FlutterError.onError = (details) {
          errors.add(details.toString());
          handler(details);
        };
        addTearDown(() => FlutterError.onError = handler);
        tester.view.physicalSize = layout.size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final session = ['admin-home', 'admin-drawer'].contains(page)
            ? LayoutAdminSession()
            : LayoutSession();
        final items = ItemApi(session: session, client: MockClient(respond));
        final community = LayoutCommunity(session);
        final rentals = LayoutRentals();
        final me = {'id': 'me', 'name': longName, 'isAdmin': true};
        final captureKey = GlobalKey();
        Future<void> capture(String position) async {
          if (!const bool.fromEnvironment('LAYOUT_SCREENSHOTS') ||
              !['phone', 'tablet-portrait'].contains(layout.name)) {
            return;
          }
          await tester.runAsync(() async {
            final boundary = captureKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File(
                '../../../outputs/ui-audit/$page-${layout.name}-$position.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        Widget home() => HomeScreen(
            api: session,
            itemApi: items,
            communityApi: community,
            onLogout: () {});
        Widget widget = switch (page) {
          'welcome' => WelcomeScreen(onContinue: () {}),
          'login' || 'register' => AuthScreen(api: session, onSuccess: () {}),
          'password-reset' => PasswordResetScreen(api: session),
          'change-password' => ChangePasswordPage(api: session),
          'home' ||
          'drawer' ||
          'favorites' ||
          'profile' ||
          'admin-home' ||
          'admin-drawer' =>
            home(),
          'edit-profile' || 'google-link' => ProfileEditScreen(api: session),
          'admin-listings' => AdminDirectoryPage(api: community, listings: true),
          'admin-users' => AdminDirectoryPage(api: community, listings: false),
          'settings' => SettingsScreen(api: session, onLogout: () {}),
          'categories' => const CategoriesScreen(),
          'legacy-listings' => const UserListingsScreen(),
          'history' => RentalHistoryScreen(api: session),
          'explore' || 'filters' || 'map' || 'map-selected' => ItemExplorePage(
              api: items,
              openFilters: page == 'filters',
              initialMap: page.startsWith('map'),
              renderMapTiles: false),
          'listing-detail' => ItemDetailPage(itemId: 'item', api: items),
          'create-listing' => CreateItemPage(api: items),
          'my-listings' || 'edit-listing' => MyItemsPage(api: items),
          'assistant' || 'assistant-results' => AiAssistantPage(api: items),
          'create-reservation' || 'calendar' => CreateReservationPage(
              itemId: 'item',
              itemName: longTitle,
              api: rentals,
              itemApi: items),
          'rentals' => ReservationListPage(api: rentals),
          'incoming' => IncomingRequestsPage(api: rentals),
          'rental-detail' => RentalDetailPage(
              id: '11111111-1111-4111-8111-111111111111',
              session: session,
              api: rentals),
          'evidence' => RentalEvidencePage(
              reservationId: '11111111-1111-4111-8111-111111111111',
              status: 'Approved',
              api: rentals),
          'qr' => RentalQrPage(
              reservationId: '11111111-1111-4111-8111-111111111111',
              purpose: 'Delivery',
              api: rentals),
          'camera-denied' => GuidedCapturePage(
              cameraFactory: () async =>
                  throw CameraException('CameraAccessDenied', 'denied')),
          'camera-preview' =>
            GuidedCapturePage(cameraFactory: () async => LayoutCamera()),
          'photo-review' => PhotoReviewPage(
              before: layoutPhoto,
              after: layoutPhoto,
              beforeDate: '22.12.2026 12:00',
              afterDate: '23.12.2026 12:00'),
          'payment' => TestPaymentPage(
              reservationId: '11111111-1111-4111-8111-111111111111',
              session: session,
              api: TestPaymentApi(
                  session: session, client: MockClient(respond))),
          'object-region-error' => const ObjectRegionPage(
              imageUrl: 'https://layout.test/missing',
              title: 'Eşyanın karşılaştırılacak bölgesini seç'),
          'object-region' => ObjectRegionPage(
              imageUrl: 'https://layout.test/image',
              title: 'Eşyanın karşılaştırılacak bölgesini seç',
              client: MockClient(
                  (_) async => http.Response.bytes(layoutPhoto.bytes, 200))),
          'location-picker' => const LocationPickerPage(
              initial: ApproximatePoint(39.91, 41.27), renderTiles: false),
          'community' ||
          'reviews' ||
          'review-form' ||
          'trust' ||
          'complaints' ||
          'complaint-form' ||
          'sustainability' =>
            CommunityHome(api: community, me: me),
          'admin' => adminPanel(community),
          'admin-charts' => AdminAnalyticsPage(api: community),
          'admin-payments' => AdminTestPaymentsPage(api: community),
          'notifications' => NotificationsPage(api: community),
          'notification-preferences' =>
            NotificationPreferencesPage(api: community),
          'conversations' => ConversationPage(api: community, userId: 'me'),
          'chat' => CommunityChat(
              api: community, id: 'chat', name: longName, userId: 'me'),
          _ => throw StateError(page),
        };
        await tester.pumpWidget(MaterialApp(
            theme: theme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(layout.scale),
                    padding: const EdgeInsets.only(top: 24, bottom: 24),
                    viewInsets: EdgeInsets.only(bottom: layout.keyboard)),
                child: RepaintBoundary(
                    key: captureKey,
                    child: SpaceBackground(animate: false, child: child!))),
            home: widget));
        // File and engine image decoding complete outside the fake test clock.
        await tester.runAsync(() async {
          final context = tester.element(find.byType(Scaffold).first);
          await precacheImage(
              const AssetImage('assets/branding/sharespace-logo.jpg'), context);
          if (['object-region', 'photo-review', 'camera-preview']
              .contains(page)) {
            await precacheImage(layoutPhoto, context);
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        });
        await tester.pumpAndSettle();
        if (page == 'home') {
          final search = tester.getRect(find.byType(TextField).first);
          final ai = tester.getRect(find.text('YZ Asistanı'));
          final nearby = tester.getRect(find.text('Yakınımdakiler'));
          expect(search.bottom, lessThan(ai.top));
          expect((ai.top - nearby.top).abs(), lessThan(1));
          expect(ai.right, lessThan(nearby.left));
        }
        if (page == 'register') {
          await tester.ensureVisible(find.text('Hesap oluştur'));
          await tester.tap(find.text('Hesap oluştur'));
          await tester.pumpAndSettle();
        }
        if (page == 'drawer' || page == 'favorites' || page == 'admin-drawer') {
          await tester.tap(find.byTooltip('Open navigation menu'));
          await tester.pumpAndSettle();
          if (page == 'favorites') {
            await tester.scrollUntilVisible(find.text('Favoriler'), 100,
                scrollable: find
                    .descendant(
                        of: find.byType(Drawer),
                        matching: find.byType(Scrollable))
                    .first);
            await tester.ensureVisible(find.text('Favoriler'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Favoriler'));
            await tester.pumpAndSettle();
            expect(find.text('Favorilerin'), findsOneWidget);
            expect(find.text(longTitle), findsOneWidget);
          }
        }
        if (page == 'history') {
          expect(find.text(longTitle), findsOneWidget);
          expect(find.text('Geçmiş yüklenemedi'), findsNothing);
        }
        if (page == 'object-region') {
          expect(find.byType(RegionSelectionCanvas), findsOneWidget);
          final selectedImage = find.descendant(
              of: find.byType(RegionSelectionCanvas),
              matching: find.byType(Image));
          await tester.runAsync(() => precacheImage(
              tester.widget<Image>(selectedImage).image,
              tester.element(selectedImage)));
          await tester.pumpAndSettle();
          expect(
              tester
                  .widget<RawImage>(find.descendant(
                      of: find.byType(RegionSelectionCanvas),
                      matching: find.byType(RawImage)))
                  .image,
              isNotNull);
        }
        if (page == 'profile') {
          await tester.tap(find.text('Profil'));
          await tester.pumpAndSettle();
        }
        if (page == 'edit-listing') {
          await tester.ensureVisible(find.text('Düzenle').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Düzenle').first);
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);
        }
        final communitySection = {
          'reviews': 'Değerlendirmeler',
          'review-form': 'Değerlendirmeler',
          'trust': 'Güven puanım',
          'complaints': 'Şikâyetlerim',
          'complaint-form': 'Şikâyetlerim',
          'sustainability': 'Sürdürülebilirlik raporu'
        }[page];
        if (communitySection != null) {
          await tester.scrollUntilVisible(find.text(communitySection), 120,
              scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(find.text(communitySection));
          await tester.pumpAndSettle();
          await tester.tap(find.text(communitySection));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(AppBar, communitySection), findsOneWidget);
        }
        if (page == 'map-selected') {
          await tester.ensureVisible(find.text('2 ilan'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('2 ilan'));
          await tester.pumpAndSettle();
          expect(find.text(longTitle), findsOneWidget);
        }
        final action = switch (page) {
          'google-link' => 'Google hesabımı bağla',
          'calendar' => 'Tarih seçin',
          'review-form' => longTitle,
          'complaint-form' => 'Şikâyet oluştur',
          _ => null,
        };
        if (action != null) {
          await tester.ensureVisible(find.text(action).first);
          await tester.pumpAndSettle();
          await tester.tap(find.text(action).first);
          await tester.pumpAndSettle();
        }
        if (page == 'assistant-results') {
          await tester.enterText(find.byType(TextField).first, longText);
          await tester.scrollUntilVisible(find.text('Uygun Eşyaları Bul'), 200,
              scrollable: find.byType(Scrollable).first);
          await tester.ensureVisible(find.text('Uygun Eşyaları Bul'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Uygun Eşyaları Bul'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text(longTitle), 200,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          expect(find.text(longTitle), findsOneWidget);
        }
        await capture('top');
        // Visit every lazily built vertical section, including modal forms.
        {
          for (var step = 0; step < 12; step++) {
            Finder vertical = find.byWidgetPredicate((w) =>
                w is Scrollable &&
                (w.axisDirection == AxisDirection.down ||
                    w.axisDirection == AxisDirection.up));
            if (page == 'drawer' || page == 'admin-drawer') {
              vertical =
                  find.descendant(of: find.byType(Drawer), matching: vertical);
            } else if (find.byType(AlertDialog).evaluate().isNotEmpty) {
              vertical = find.descendant(
                  of: find.byType(AlertDialog), matching: vertical);
            } else if (find.byType(BottomSheet).evaluate().isNotEmpty) {
              vertical = find.descendant(
                  of: find.byType(BottomSheet), matching: vertical);
            }
            if (vertical.evaluate().isEmpty) break;
            final state = tester.state<ScrollableState>(vertical.first);
            if (!state.position.hasContentDimensions ||
                state.position.pixels >= state.position.maxScrollExtent) {
              break;
            }
            state.position.jumpTo(
                (state.position.pixels + layout.size.height * .7).clamp(
                    state.position.minScrollExtent,
                    state.position.maxScrollExtent));
            await tester.pumpAndSettle();
          }
        }
        await capture('bottom');
        expect(tester.takeException(), isNull,
            reason: '$page on ${layout.name}\n${errors.join('\n')}');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        community.close();
      });
    }
  }
}
