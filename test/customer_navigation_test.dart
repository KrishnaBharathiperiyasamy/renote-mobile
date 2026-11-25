import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:renote_mobile/features/customers/screens/customers_screen.dart';
import 'package:renote_mobile/features/dashboard/screens/dashboard_screen.dart';
import 'package:renote_mobile/models/company_model.dart';
import 'package:renote_mobile/models/customer_model.dart';
import 'package:renote_mobile/providers/company_provider.dart';
import 'package:renote_mobile/providers/customer_provider.dart';
import 'package:renote_mobile/providers/invoice_provider.dart';
import 'package:renote_mobile/providers/quotation_provider.dart';
import 'package:renote_mobile/shared/widgets/app_drawer.dart';

class _TestCompanyNotifier extends CompanyNotifier {
  final CompanyModel company;
  _TestCompanyNotifier(this.company);
  @override
  CompanyState build() => CompanyState(companies: [company], selectedCompany: company);
  @override
  Future<void> loadCompanies() async {}
}

class _TestCustomerNotifier extends CustomerNotifier {
  final List<CustomerModel> list;
  _TestCustomerNotifier(this.list);
  @override
  CustomerState build() => CustomerState(customers: list);
  @override
  Future<void> loadCustomers() async {}
}

class _TestInvoiceNotifier extends InvoiceNotifier {
  @override
  InvoiceState build() => InvoiceState(invoices: []);
  @override
  Future<void> loadInvoices() async {}
}

class _TestQuotationNotifier extends QuotationNotifier {
  @override
  QuotationState build() => QuotationState(quotations: []);
  @override
  Future<void> loadQuotations() async {}
}

void main() {
  final testCompany = CompanyModel(
    id: 'comp_1',
    name: 'Apex Global Enterprises',
    phone: '9876543210',
    gstNo: '33AAAAA0000A1Z5',
  );

  final testCustomers = [
    CustomerModel(
      id: 'cust_01',
      name: 'Krishna Traders',
      phone: '9845011223',
      city: 'Coimbatore',
      companyType: 'Retail & Wholesale',
      createdAt: '2026-11-20T10:00:00.000Z',
    ),
    CustomerModel(
      id: 'cust_02',
      name: 'Venkatesh Enterprises',
      phone: '9845099887',
      city: 'Bangalore',
      companyType: 'Manufacturing & Industrial',
      createdAt: '2026-11-22T10:00:00.000Z',
    ),
  ];

  group('Customer Navigation Tests', () {
    testWidgets('Clicking Customers option from Dashboard navigates directly to Customers screen and does NOT open drawer', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const Scaffold(
              drawer: AppDrawer(),
              body: DashboardScreen(),
            ),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => _TestCompanyNotifier(testCompany)),
            customerProvider.overrideWith(() => _TestCustomerNotifier(testCustomers)),
            invoiceProvider.overrideWith(() => _TestInvoiceNotifier()),
            quotationProvider.overrideWith(() => _TestQuotationNotifier()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Find the Customers stat card on the dashboard
      final customersStat = find.widgetWithText(InkWell, 'Customers');
      expect(customersStat, findsWidgets);

      // Verify drawer is NOT open initially
      expect(find.text('CREATE & MANAGE'), findsNothing);

      // Tap Customers option
      await tester.tap(customersStat.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Verify that we navigated to the Customers screen
      expect(find.byType(CustomersScreen), findsOneWidget);
      expect(find.text('Krishna Traders'), findsOneWidget);
      expect(find.text('Venkatesh Enterprises'), findsOneWidget);

      // Verify drawer was NOT opened unexpectedly
      expect(find.text('CREATE & MANAGE'), findsNothing);
    });

    testWidgets('Clicking Customer recent activity on Dashboard navigates directly to Customers screen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const Scaffold(
              drawer: AppDrawer(),
              body: DashboardScreen(),
            ),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => _TestCompanyNotifier(testCompany)),
            customerProvider.overrideWith(() => _TestCustomerNotifier(testCustomers)),
            invoiceProvider.overrideWith(() => _TestInvoiceNotifier()),
            quotationProvider.overrideWith(() => _TestQuotationNotifier()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Find the Customer activity item in the recent activity list
      final customerActivity = find.text('Customer Added: Venkatesh Enterprises');
      await tester.scrollUntilVisible(customerActivity, 200);
      expect(customerActivity, findsOneWidget);

      // Tap the customer activity item
      await tester.tap(customerActivity);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Verify that it navigated to the Customers screen
      expect(find.byType(CustomersScreen), findsOneWidget);
      expect(find.text('Venkatesh Enterprises'), findsOneWidget);
    });

    testWidgets('Clicking My Customers in sidebar / AppDrawer navigates to Customers screen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => Scaffold(
              key: scaffoldKey,
              drawer: const AppDrawer(),
              body: const Center(child: Text('Dashboard Content')),
            ),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            companyProvider.overrideWith(() => _TestCompanyNotifier(testCompany)),
            customerProvider.overrideWith(() => _TestCustomerNotifier(testCustomers)),
            invoiceProvider.overrideWith(() => _TestInvoiceNotifier()),
            quotationProvider.overrideWith(() => _TestQuotationNotifier()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Explicitly open the drawer
      scaffoldKey.currentState?.openDrawer();
      await tester.pumpAndSettle();

      // Verify drawer is open
      expect(find.text('CREATE & MANAGE'), findsOneWidget);
      expect(find.text('My Customers'), findsOneWidget);

      // Tap 'My Customers' option
      await tester.tap(find.text('My Customers'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Verify navigation to Customers screen
      expect(find.byType(CustomersScreen), findsOneWidget);
      expect(find.text('Krishna Traders'), findsOneWidget);
    });
  });
}
