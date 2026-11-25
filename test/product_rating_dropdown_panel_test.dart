import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/features/marketplace/screens/product_details_screen.dart';
import 'package:renote_mobile/models/marketplace_item_model.dart';
import 'package:renote_mobile/providers/marketplace_provider.dart';

class TestMarketplaceNotifier extends MarketplaceNotifier {
  final MarketplaceItemModel initialItem;
  TestMarketplaceNotifier(this.initialItem);

  @override
  MarketplaceState build() => MarketplaceState(items: [initialItem]);

  @override
  Future<void> rateItem(String itemId, double rating) async {
    final index = state.items.indexWhere((it) => it.id == itemId);
    if (index != -1) {
      final current = state.items[index];
      final newCount = current.ratingsCount + 1;
      final newAvg =
          ((current.averageRating * current.ratingsCount) + rating) / newCount;
      final updated = current.copyWith(
        ratingsCount: newCount,
        averageRating: double.parse(newAvg.toStringAsFixed(1)),
      );
      state = state.copyWith(items: [updated]);
    }
  }
}

void main() {
  group('Marketplace Rating Panel Bottom Overlay Tests', () {
    final testItem = MarketplaceItemModel(
      id: 'yamaha_100',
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
      timeAgo: '5h ago',
      averageRating: 3.5,
      ratingsCount: 0,
      viewsCount: 0,
      likesCount: 1,
    );

    testWidgets('Seller card displays rating on right with Rate button',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider
                .overrideWith(() => TestMarketplaceNotifier(testItem)),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      // Verify Seller & Business Info card elements
      expect(find.text('Seller & Business Info'), findsOneWidget);
      expect(find.text('ReNote Merchant'), findsOneWidget);
      expect(find.text('Rep: Krishna Bharathi'), findsOneWidget);

      // Verify rating display on the right
      expect(find.text('3.5'), findsOneWidget);
      expect(find.text('(0 ratings)'), findsOneWidget);
      expect(find.text('0 views • 1 buyers'), findsOneWidget);

      final rateBtnFinder = find.widgetWithText(OutlinedButton, 'Rate');
      expect(rateBtnFinder, findsOneWidget);

      // Verify Rate button is on the right of the seller info
      final sellerNamePos = tester.getTopLeft(find.text('ReNote Merchant'));
      final rateBtnPos = tester.getTopLeft(rateBtnFinder);
      expect(rateBtnPos.dx, greaterThan(sellerNamePos.dx));

      // Initially, rating overlay is collapsed
      expect(find.text('Rate this Product'), findsNothing);
      expect(find.text('Submit Rating'), findsNothing);
    });

    testWidgets(
        'Tapping Rate displays bottom overlay covering Call Seller & WhatsApp buttons without unmounting them',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider
                .overrideWith(() => TestMarketplaceNotifier(testItem)),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      // Initial positions of Call Seller and WhatsApp
      final callSellerFinder = find.text('Call Seller');
      final whatsappFinder = find.text('WhatsApp');
      expect(callSellerFinder, findsOneWidget);
      expect(whatsappFinder, findsOneWidget);

      final callSellerInitialPos = tester.getTopLeft(callSellerFinder);
      final whatsappInitialPos = tester.getTopLeft(whatsappFinder);

      // Tap Rate button
      final rateBtnFinder = find.widgetWithText(OutlinedButton, 'Rate');
      await tester.tap(rateBtnFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Verify bottom overlay panel elements
      expect(find.text('Rate this Product'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.text('Submit Rating'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // 2. Verify 5 large star icons in row
      final starIcons = find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            (widget.icon == Icons.star || widget.icon == Icons.star_border) &&
            (widget.size == 38 || widget.size == 32),
      );
      expect(starIcons, findsNWidgets(5));

      // 3. Verify bottom overlay is at the bottom of the screen (overlapping contact buttons)
      final panelHeaderPos = tester.getTopLeft(find.text('Rate this Product'));
      final sellerCardPos = tester.getTopLeft(find.text('Seller & Business Info'));
      expect(panelHeaderPos.dy, greaterThan(sellerCardPos.dy));

      // Contact buttons are still in the widget tree underneath at identical positions
      expect(callSellerFinder, findsOneWidget);
      expect(whatsappFinder, findsOneWidget);
      expect(tester.getTopLeft(callSellerFinder).dy, equals(callSellerInitialPos.dy));
      expect(tester.getTopLeft(whatsappFinder).dy, equals(whatsappInitialPos.dy));

      // 4. Outside tap closes the floating panel
      await tester.tapAt(const Offset(30, 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate this Product'), findsNothing);
      expect(callSellerFinder, findsOneWidget);
      expect(whatsappFinder, findsOneWidget);
    });

    testWidgets('Closing bottom overlay via close (X) icon collapses overlay',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider
                .overrideWith(() => TestMarketplaceNotifier(testItem)),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Rate'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate this Product'), findsOneWidget);

      // Tap close (X icon)
      final closeIcon = find.byIcon(Icons.close);
      expect(closeIcon, findsOneWidget);
      await tester.tap(closeIcon);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate this Product'), findsNothing);
      expect(find.text('Call Seller'), findsOneWidget);
    });

    testWidgets('Closing bottom overlay via Cancel button collapses overlay',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider
                .overrideWith(() => TestMarketplaceNotifier(testItem)),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Rate'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate this Product'), findsOneWidget);

      // Tap Cancel button
      final cancelBtn = find.text('Cancel');
      expect(cancelBtn, findsOneWidget);
      await tester.tap(cancelBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate this Product'), findsNothing);
      expect(find.text('Call Seller'), findsOneWidget);
    });

    testWidgets(
        'Submitting rating updates displayed average and count, then closes overlay',
        (tester) async {
      tester.view.physicalSize = const Size(393 * 2, 852 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            marketplaceProvider
                .overrideWith(() => TestMarketplaceNotifier(testItem)),
          ],
          child: MaterialApp(
            home: ProductDetailsScreen(item: testItem),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -300));
      await tester.pump();

      // Initial state
      expect(find.text('3.5'), findsOneWidget);
      expect(find.text('(0 ratings)'), findsOneWidget);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Rate'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Select 5th star (5 stars)
      final starIcons = find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            (widget.icon == Icons.star || widget.icon == Icons.star_border) &&
            (widget.size == 38 || widget.size == 32),
      );
      expect(starIcons, findsNWidgets(5));
      await tester.tap(starIcons.at(4));
      await tester.pump(const Duration(milliseconds: 50));

      // Tap Submit Rating
      await tester.tap(find.text('Submit Rating'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Overlay collapsed
      expect(find.text('Rate this Product'), findsNothing);

      // Rating updated in UI: (3.5 * 0 + 5.0) / 1 = 5.0, count = 1
      expect(find.text('(1 ratings)'), findsOneWidget);
      expect(find.text('5.0'), findsOneWidget);
    });

    testWidgets(
        'Responsive zero-overflow verification at 320px, 360px, and 393px in Dark and Light themes',
        (tester) async {
      for (final width in [320.0, 360.0, 393.0]) {
        for (final isDark in [false, true]) {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                marketplaceProvider
                    .overrideWith(() => TestMarketplaceNotifier(testItem)),
              ],
              child: MaterialApp(
                theme: isDark ? ThemeData.dark() : ThemeData.light(),
                home: ProductDetailsScreen(item: testItem),
              ),
            ),
          );
          await tester.pump();

          final rateBtnFinder = find.widgetWithText(OutlinedButton, 'Rate');
          await tester.scrollUntilVisible(rateBtnFinder, 100);
          await tester.pump();

          expect(tester.takeException(), isNull,
              reason: 'Overflow before expand on width $width, isDark=$isDark');

          // Open bottom rating overlay
          await tester.tap(rateBtnFinder);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));

          expect(tester.takeException(), isNull,
              reason: 'Overflow after expand on width $width, isDark=$isDark');
          expect(find.text('Rate this Product'), findsOneWidget);
          expect(find.text('Submit Rating'), findsOneWidget);

          // Close overlay
          await tester.tap(find.text('Cancel'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
    });
  });
}
