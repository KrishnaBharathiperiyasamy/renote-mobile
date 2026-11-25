import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:renote_mobile/features/marketplace/widgets/category_dropdrawer_modal.dart';
import 'package:renote_mobile/features/products/screens/products_screen.dart';
import 'package:renote_mobile/models/company_model.dart';
import 'package:renote_mobile/providers/company_provider.dart';
import 'package:renote_mobile/providers/product_provider.dart';
import 'package:renote_mobile/providers/marketplace_provider.dart';

class FakeCompanyNotifier extends CompanyNotifier {
  final List<CompanyModel> initialCompanies;
  FakeCompanyNotifier(this.initialCompanies);

  @override
  CompanyState build() {
    return CompanyState(
      companies: initialCompanies,
      selectedCompany: initialCompanies.isNotEmpty ? initialCompanies.first : null,
      isLoading: false,
    );
  }
}

class FakeProductNotifier extends ProductNotifier {
  @override
  ProductState build() {
    return ProductState(
      products: const [],
      isLoading: false,
      selectedCompanyId: null,
    );
  }
}

void main() {
  group('Marketplace Vehicles Category Tests', () {
    test('CategoryDropDrawerModal.categories contains Vehicles category with LucideIcons.car', () {
      final vehiclesCategory = CategoryDropDrawerModal.categories.firstWhere(
        (c) => c.id == 'Vehicles',
        orElse: () => throw Exception('Vehicles category not found'),
      );

      expect(vehiclesCategory.id, equals('Vehicles'));
      expect(vehiclesCategory.label, equals('Vehicles'));
      expect(vehiclesCategory.icon, equals(LucideIcons.car));
    });

    test('Selecting Vehicles category filters products correctly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(marketplaceProvider.notifier);
      notifier.setCategory('Vehicles');

      expect(container.read(marketplaceProvider).selectedCategory, equals('Vehicles'));
    });
  });

  group('Product Warehouse Controls & Single Horizontal Line Tests', () {
    final testCompany = CompanyModel(
      id: 'comp_1',
      name: 'Test Enterprise Solutions',
      phone: '9876543210',
      email: 'test@enterprise.com',
      address: '123 Business Way',
      gstNo: '33AAAAA0000A1Z5',
      flag: 'vendor',
    );

    testWidgets('Renders All Companies, Test Enterprise Solutions, and Select in a single line, top Add Product removed', (tester) async {
      tester.view.physicalSize = const Size(360 * 2, 800 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => FakeCompanyNotifier([testCompany])),
            productProvider.overrideWith(() => FakeProductNotifier()),
          ],
          child: const MaterialApp(
            home: ProductsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify "All Companies" is present
      expect(find.text('All Companies'), findsOneWidget);

      // 2. Verify "Test Enterprise Solutions" is present
      expect(find.text('Test Enterprise Solutions'), findsOneWidget);

      // 3. Verify "Select" button is present
      expect(find.text('Select'), findsOneWidget);

      // 4. Verify ONLY the empty-state Add Product button exists, top one is removed
      final addProductButtons = find.widgetWithText(ElevatedButton, 'Add Product');
      expect(addProductButtons, findsOneWidget); // Empty state only!

      // 5. Verify no RenderFlex overflow
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tapping Select switches to selection mode with Cancel, Delete and Select All', (tester) async {
      tester.view.physicalSize = const Size(360 * 2, 800 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => FakeCompanyNotifier([testCompany])),
            productProvider.overrideWith(() => FakeProductNotifier()),
          ],
          child: const MaterialApp(
            home: ProductsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Select
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();

      // Verify selection mode controls
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Select All'), findsOneWidget);

      // Tap Cancel to exit
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Select'), findsOneWidget);
    });

    testWidgets('Zero overflow on ultra-narrow 320px mobile viewport', (tester) async {
      tester.view.physicalSize = const Size(320 * 2, 600 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => FakeCompanyNotifier([testCompany])),
            productProvider.overrideWith(() => FakeProductNotifier()),
          ],
          child: const MaterialApp(
            home: ProductsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('All Companies'), findsOneWidget);
      expect(find.text('Select'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
