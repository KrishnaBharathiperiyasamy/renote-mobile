import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/models/invoice_model.dart';
import 'package:renote_mobile/models/quotation_model.dart';
import 'package:renote_mobile/features/invoices/screens/create_invoice_screen.dart';

void main() {
  group('InvoiceModel Payment Status Persistence Tests', () {
    test('InvoiceModel.fromJson normalizes and preserves Paid status', () {
      final json = {
        '_id': 'inv-123',
        'invoiceID': 'I/26-27/0001',
        'status': 'Paid',
        'customers': [{'name': 'Ramesh'}],
        'products': [
          {'name': 'Laptop', 'quantity': 1, 'price': 50000, 'gst': 18}
        ],
      };
      final model = InvoiceModel.fromJson(json);
      expect(model.status, equals('Paid'));
      expect(model.isPaid, isTrue);

      final exported = model.toJson();
      expect(exported['status'], equals('Paid'));
      expect(exported['paymentStatus'], equals('Paid'));
    });

    test('InvoiceModel.fromJson normalizes lowercase "paid" to "Paid"', () {
      final json = {
        '_id': 'inv-124',
        'invoiceID': 'I/26-27/0002',
        'status': 'paid',
      };
      final model = InvoiceModel.fromJson(json);
      expect(model.status, equals('Paid'));
      expect(model.isPaid, isTrue);
    });

    test('InvoiceModel.fromJson handles Pending status', () {
      final json = {
        '_id': 'inv-125',
        'invoiceID': 'I/26-27/0003',
        'status': 'Pending',
      };
      final model = InvoiceModel.fromJson(json);
      expect(model.status, equals('Pending'));
      expect(model.isPaid, isFalse);

      final exported = model.toJson();
      expect(exported['status'], equals('Pending'));
      expect(exported['paymentStatus'], equals('Pending'));
    });

    test('InvoiceModel.fromJson handles Partially Paid status', () {
      final json = {
        '_id': 'inv-126',
        'invoiceID': 'I/26-27/0004',
        'status': 'Partially Paid',
      };
      final model = InvoiceModel.fromJson(json);
      expect(model.status, equals('Partially Paid'));
      expect(model.isPaid, isFalse);

      final exported = model.toJson();
      expect(exported['status'], equals('Partially Paid'));
      expect(exported['paymentStatus'], equals('Partially Paid'));
    });

    test('InvoiceModel.fromJson defaults missing or null status to Pending', () {
      final json = {
        '_id': 'inv-127',
        'invoiceID': 'I/26-27/0005',
      };
      final model = InvoiceModel.fromJson(json);
      expect(model.status, equals('Pending'));
      expect(model.isPaid, isFalse);
    });
  });

  group('CreateInvoiceScreen Payment Status Lifecycle Widget Tests', () {
    testWidgets('Edit mode with status Paid initializes dropdown to Paid',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final paidInvoice = InvoiceModel(
        id: 'inv-test-paid',
        invoiceId: 'I/26-27/0001',
        customerName: 'Ramesh',
        status: 'Paid',
        items: [
          DocumentItem(
            product: 'Services',
            price: 1000,
            qty: 1,
            unit: 'Pcs',
            gst: 18,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CreateInvoiceScreen(initialInvoice: paidInvoice),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // Verify that the dropdown displays "Paid"
      expect(find.text('Edit Tax Invoice #I/26-27/0001'), findsOneWidget);
      expect(find.text('Paid'), findsOneWidget);
    });

    testWidgets('Edit mode with status Pending initializes dropdown to Pending',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final pendingInvoice = InvoiceModel(
        id: 'inv-test-pending',
        invoiceId: 'I/26-27/0002',
        customerName: 'Suresh',
        status: 'Pending',
        items: [
          DocumentItem(
            product: 'Goods',
            price: 500,
            qty: 2,
            unit: 'Pcs',
            gst: 18,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CreateInvoiceScreen(initialInvoice: pendingInvoice),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Edit Tax Invoice #I/26-27/0002'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
    });

    testWidgets(
        'Edit mode with status Partially Paid initializes dropdown to Partially Paid',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final partialInvoice = InvoiceModel(
        id: 'inv-test-partial',
        invoiceId: 'I/26-27/0003',
        customerName: 'Mahesh',
        status: 'Partially Paid',
        items: [
          DocumentItem(
            product: 'Consulting',
            price: 1500,
            qty: 1,
            unit: 'Hours',
            gst: 18,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CreateInvoiceScreen(initialInvoice: partialInvoice),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Edit Tax Invoice #I/26-27/0003'), findsOneWidget);
      expect(find.text('Partially Paid'), findsOneWidget);
    });

    testWidgets('New Invoice defaults to Pending and updates when Paid selected',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: CreateInvoiceScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Create Tax Invoice'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);

      // Tap on the Payment Status dropdown to open it
      await tester.tap(find.text('Pending'));
      await tester.pump(const Duration(milliseconds: 300));

      // Select 'Paid' from the menu
      final paidItem = find.text('Paid').last;
      await tester.tap(paidItem);
      await tester.pump(const Duration(milliseconds: 300));

      // Now "Paid" should be displayed as selected in the dropdown
      expect(find.text('Paid'), findsOneWidget);
    });
  });
}
