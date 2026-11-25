import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/features/marketplace/screens/product_details_screen.dart';
import 'package:renote_mobile/models/marketplace_item_model.dart';
import 'package:renote_mobile/providers/marketplace_provider.dart';

const String artifactDir = 'C:/Users/sri/.gemini/antigravity/brain/940b221b-f429-4fde-932d-7a154d68c9f8';

class FakeMarketplaceNotifier extends MarketplaceNotifier {
  @override
  MarketplaceState build() => MarketplaceState(items: const []);
}

void main() {
  group('ProductDetailsScreen Image Height & Details Layout Tests', () {
    final testItem = MarketplaceItemModel(
      id: 'item_yamaha_100',
      title: 'Yamaha rx 100',
      description: 'In good condition',
      price: 100000,
      category: 'Vehicles',
      location: 'Coimbatore',
      phone: '9876543210',
      image: 'https://example.com/yamaha.jpg',
      condition: 'Brand New',
      companyName: 'ReNote Merchant',
      sellerName: 'Krishna Bharathi',
      timeAgo: '21m ago',
      averageRating: 4.0,
      ratingsCount: 0,
      viewsCount: 0,
      likesCount: 0,
    );

    testWidgets('Product image container height is 450 and content renders below it', (tester) async {
      tester.view.physicalSize = const Size(398 * 2, 859 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider.overrideWith(() => FakeMarketplaceNotifier()),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      // 1. Verify Image container height is 450
      final imageContainerFinder = find.byWidgetPredicate(
        (widget) => widget is Container && widget.constraints?.maxHeight == 450,
      );
      expect(imageContainerFinder, findsOneWidget);

      final renderBox = tester.renderObject(imageContainerFinder) as RenderBox;
      expect(renderBox.size.height, equals(450));

      // 2. Verify "Tap to zoom" is present
      expect(find.text('Tap to zoom'), findsOneWidget);

      // 3. Verify category & condition
      expect(find.text('VEHICLES'), findsOneWidget);
      expect(find.text('Brand New'), findsOneWidget);

      // 4. Verify title & price
      expect(find.text('Yamaha rx 100'), findsWidgets);
      expect(find.text('₹1,00,000'), findsOneWidget);

      // 5. Verify location
      expect(find.text('Coimbatore'), findsOneWidget);

      // 6. Scroll down to verify seller info, description, and action buttons
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      expect(find.text('Seller & Business Info'), findsOneWidget);
      expect(find.text('ReNote Merchant'), findsOneWidget);
      expect(find.text('Rep: Krishna Bharathi'), findsOneWidget);
      expect(find.text('Description'), findsOneWidget);
      expect(find.text('In good condition'), findsOneWidget);
      expect(find.text('Call Seller'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
    });

    testWidgets('Description is positioned on the right of product info and rating is on the right of seller info', (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider.overrideWith(() => FakeMarketplaceNotifier()),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      // Scroll so details are visible
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      // 1. Verify description is on screen exactly once (no duplicate standalone card)
      expect(find.text('Description'), findsOneWidget);
      expect(find.text('In good condition'), findsOneWidget);

      // 2. Verify rating and Rate button are on screen exactly once (no duplicate standalone card)
      expect(find.text('4.0'), findsOneWidget);
      expect(find.text('(0 ratings)'), findsOneWidget);
      expect(find.text('Rate'), findsOneWidget);

      // 3. Verify horizontal relative positioning: Description is to the right of Title
      final titleBox = tester.getTopLeft(find.text('Yamaha rx 100').last);
      final descBox = tester.getTopLeft(find.text('Description'));
      expect(descBox.dx, greaterThan(titleBox.dx));

      // 4. Verify horizontal relative positioning: Rate button is to the right of Seller Info
      final sellerBox = tester.getTopLeft(find.text('ReNote Merchant'));
      final rateBox = tester.getTopLeft(find.text('Rate'));
      expect(rateBox.dx, greaterThan(sellerBox.dx));

      // 5. Test Rate button functionality: clicking Rate expands the inline rating area
      await tester.tap(find.text('Rate'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Rate this Product'), findsOneWidget);
      expect(find.text('Submit Rating'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      await tester.ensureVisible(find.text('Cancel'));
      await tester.pump();
      await tester.tap(find.text('Cancel'));
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('Responsive layouts render cleanly without overflow at 320px, 360px, and 393px in Light and Dark themes', (tester) async {
      for (final width in [320.0, 360.0, 393.0]) {
        for (final isDark in [false, true]) {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                marketplaceProvider.overrideWith(() => FakeMarketplaceNotifier()),
              ],
              child: MaterialApp(
                theme: isDark ? ThemeData.dark() : ThemeData.light(),
                home: ProductDetailsScreen(item: testItem),
              ),
            ),
          );
          await tester.pump();

          expect(tester.takeException(), isNull, reason: 'Failed at width $width with isDark=$isDark');

          // Scroll through content
          await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
          await tester.pump();

          expect(tester.takeException(), isNull, reason: 'Failed after scroll at width $width with isDark=$isDark');
          expect(find.text('Description'), findsOneWidget);
          expect(find.text('Rate'), findsOneWidget);
        }
      }
    });
  });
}
