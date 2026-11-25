import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:renote_mobile/features/marketplace/screens/product_details_screen.dart';
import 'package:renote_mobile/models/marketplace_item_model.dart';
import 'package:renote_mobile/providers/marketplace_provider.dart';
import 'package:renote_mobile/core/theme/app_theme.dart';

class FakeMarketplaceNotifier extends MarketplaceNotifier {
  @override
  MarketplaceState build() => MarketplaceState(items: const []);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final List<String> launchedUrls = [];
  bool failNativeWhatsApp = false;
  bool failAllLaunches = false;
  bool throwExceptionOnNative = false;

  setUp(() {
    launchedUrls.clear();
    failNativeWhatsApp = false;
    failAllLaunches = false;
    throwExceptionOnNative = false;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      if (methodCall.method == 'launch') {
        final url = methodCall.arguments['url'] as String? ?? '';
        launchedUrls.add(url);

        if (failAllLaunches) {
          return false;
        }

        if (url.startsWith('whatsapp://')) {
          if (throwExceptionOnNative) {
            throw PlatformException(
              code: 'ACTIVITY_NOT_FOUND',
              message: 'No WhatsApp activity found',
            );
          }
          if (failNativeWhatsApp) {
            return false;
          }
        }

        return true;
      }
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('WhatsApp Phone Number Normalization Tests', () {
    test('Normalizes standard 10-digit Indian numbers with 91 prefix', () {
      final result = normalizeWhatsAppNumber('9876543210');
      expect(result, '919876543210');
    });

    test('Strips leading zero and adds 91 prefix for 11-digit numbers starting with 0', () {
      final result = normalizeWhatsAppNumber('09876543210');
      expect(result, '919876543210');
    });

    test('Handles multiple leading zeros correctly', () {
      final result = normalizeWhatsAppNumber('009876543210');
      expect(result, '919876543210');
    });

    test('Preserves existing +91 and 91 international country codes', () {
      expect(normalizeWhatsAppNumber('+91 98765 43210'), '919876543210');
      expect(normalizeWhatsAppNumber('+91-9876543210'), '919876543210');
      expect(normalizeWhatsAppNumber('919876543210'), '919876543210');
    });

    test('Falls back to seller regular phone number when WhatsApp number is empty or whitespace', () {
      expect(
        normalizeWhatsAppNumber('', fallbackPhone: '9876543210'),
        '919876543210',
      );
      expect(
        normalizeWhatsAppNumber('   ', fallbackPhone: '09876543210'),
        '919876543210',
      );
      expect(
        normalizeWhatsAppNumber(null, fallbackPhone: '+91 9876543210'),
        '919876543210',
      );
    });

    test('Prefers WhatsApp number when both WhatsApp and regular phone are provided', () {
      final result = normalizeWhatsAppNumber(
        '9998887770',
        fallbackPhone: '8887776660',
      );
      expect(result, '919998887770');
    });

    test('Returns null when both phone numbers are empty, null, or invalid', () {
      expect(normalizeWhatsAppNumber(''), isNull);
      expect(normalizeWhatsAppNumber(null), isNull);
      expect(normalizeWhatsAppNumber('', fallbackPhone: ''), isNull);
      expect(normalizeWhatsAppNumber('  ', fallbackPhone: '   '), isNull);
      expect(normalizeWhatsAppNumber('12345'), isNull); // Too short
      expect(normalizeWhatsAppNumber('abcdefg'), isNull); // No digits
    });
  });

  group('WhatsApp URI Generation Tests', () {
    test('generateNativeWhatsAppUri generates correct whatsapp://send scheme', () {
      final uri = generateNativeWhatsAppUri(
        '919876543210',
        'Auto-Refreshed Listing',
        2499,
      );
      expect(uri.scheme, 'whatsapp');
      expect(uri.host, 'send');
      expect(uri.queryParameters['phone'], '919876543210');
      expect(
        uri.queryParameters['text'],
        'Hi, I am interested in your ReNote listing: Auto-Refreshed Listing (₹2499)',
      );
    });

    test('generateWebWhatsAppUri generates correct https://wa.me/ universal link', () {
      final uri = generateWebWhatsAppUri(
        '919876543210',
        'Auto-Refreshed Listing',
        2499,
      );
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/919876543210');
      expect(
        uri.queryParameters['text'],
        'Hi, I am interested in your ReNote listing: Auto-Refreshed Listing (₹2499)',
      );
    });
  });

  group('ProductDetailsScreen WhatsApp Messaging Widget Tests', () {
    Widget createTestWidget(MarketplaceItemModel item) {
      return ProviderScope(
        overrides: [
          marketplaceProvider.overrideWith(() => FakeMarketplaceNotifier()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: ProductDetailsScreen(item: item),
        ),
      );
    }

    testWidgets('Tapping WhatsApp button launches native WhatsApp scheme directly', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final item = MarketplaceItemModel(
        id: 'item_001',
        title: 'Auto-Refreshed Marketplace Listing',
        category: 'Electronics',
        price: 2499.0,
        image: 'https://example.com/item.png',
        phone: '9092024444',
        whatsapp: '9092024444',
      );

      await tester.pumpWidget(createTestWidget(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final waButton = find.widgetWithText(ElevatedButton, 'WhatsApp');
      expect(waButton, findsOneWidget);

      await tester.tap(waButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(launchedUrls.length, 1);
      expect(launchedUrls.first, startsWith('whatsapp://send?phone=919092024444'));
      expect(launchedUrls.first, contains('Auto-Refreshed%20Marketplace%20Listing'));
    });

    testWidgets('Falls back to regular phone number when whatsapp field is empty', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final item = MarketplaceItemModel(
        id: 'item_002',
        title: 'Phone Fallback Listing',
        category: 'Electronics',
        price: 1500.0,
        image: 'https://example.com/item.png',
        phone: '09876543210',
        whatsapp: '', // Empty WhatsApp number
      );

      await tester.pumpWidget(createTestWidget(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final waButton = find.widgetWithText(ElevatedButton, 'WhatsApp');
      await tester.tap(waButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(launchedUrls.length, 1);
      expect(launchedUrls.first, startsWith('whatsapp://send?phone=919876543210'));
    });

    testWidgets('Falls back to https://wa.me/ web URL when native WhatsApp launch fails', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      failNativeWhatsApp = true; // Native returns false

      final item = MarketplaceItemModel(
        id: 'item_003',
        title: 'Fallback Web Listing',
        category: 'Electronics',
        price: 999.0,
        image: 'https://example.com/item.png',
        phone: '9876543210',
        whatsapp: '9876543210',
      );

      await tester.pumpWidget(createTestWidget(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final waButton = find.widgetWithText(ElevatedButton, 'WhatsApp');
      await tester.tap(waButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Should have attempted native first, then fallen back to web
      expect(launchedUrls.length, 2);
      expect(launchedUrls[0], startsWith('whatsapp://send'));
      expect(launchedUrls[1], startsWith('https://wa.me/919876543210'));
    });

    testWidgets('Falls back to https://wa.me/ when native WhatsApp throws PlatformException', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      throwExceptionOnNative = true; // Native throws

      final item = MarketplaceItemModel(
        id: 'item_004',
        title: 'Exception Fallback Listing',
        category: 'Electronics',
        price: 750.0,
        image: 'https://example.com/item.png',
        phone: '9876543210',
        whatsapp: '9876543210',
      );

      await tester.pumpWidget(createTestWidget(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final waButton = find.widgetWithText(ElevatedButton, 'WhatsApp');
      await tester.tap(waButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(launchedUrls.length, 2);
      expect(launchedUrls[0], startsWith('whatsapp://send'));
      expect(launchedUrls[1], startsWith('https://wa.me/919876543210'));
    });

    testWidgets('Shows error SnackBar when no phone number exists for seller', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final item = MarketplaceItemModel(
        id: 'item_005',
        title: 'No Phone Listing',
        category: 'Electronics',
        price: 500.0,
        image: 'https://example.com/item.png',
        phone: '',
        whatsapp: '',
      );

      await tester.pumpWidget(createTestWidget(item));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final waButton = find.widgetWithText(ElevatedButton, 'WhatsApp');
      await tester.tap(waButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // No launch should be attempted
      expect(launchedUrls.isEmpty, isTrue);
      expect(
        find.text('Seller contact number is not available for WhatsApp'),
        findsOneWidget,
      );
    });
  });
}
