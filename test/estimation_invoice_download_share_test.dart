import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/features/quotations/screens/quotations_screen.dart';
import 'package:renote_mobile/features/invoices/screens/invoices_screen.dart';
import 'package:renote_mobile/models/quotation_model.dart';
import 'package:renote_mobile/models/invoice_model.dart';
import 'package:renote_mobile/providers/quotation_provider.dart';
import 'package:renote_mobile/providers/invoice_provider.dart';
import 'package:renote_mobile/services/pdf_service.dart';

class MockQuotationNotifier extends QuotationNotifier {
  final List<QuotationModel> initialList;
  MockQuotationNotifier(this.initialList);

  @override
  QuotationState build() => QuotationState(quotations: initialList);

  @override
  Future<void> loadQuotations() async {}
}

class MockInvoiceNotifier extends InvoiceNotifier {
  final List<InvoiceModel> initialList;
  MockInvoiceNotifier(this.initialList);

  @override
  InvoiceState build() => InvoiceState(invoices: initialList);

  @override
  Future<void> loadInvoices() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final tempTestDir = Directory.systemTemp.createTempSync('renote_pdf_test_');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async => tempTestDir.path,
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (MethodCall methodCall) async => true,
    );
  });

  tearDownAll(() {
    try {
      tempTestDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  final sampleQuotation = QuotationModel(
    id: 'est_001',
    estimateId: 'E2611001',
    vendorCompanyId: 'comp_1',
    vendorCompanyName: 'KrishTech Computers',
    customerName: 'Acme Industries',
    customerPhone: '9876543210',
    customerEmail: 'acme@example.com',
    customerAddress: 'Bangalore, Karnataka',
    customerGstNo: '29ABCDE1234F1Z5',
    items: [
      DocumentItem(
        product: 'High End Workstation',
        price: 75000.0,
        qty: 1.0,
        gst: 18.0,
        unit: 'Pcs',
        hsn: '847130',
      ),
    ],
    subtotal: 75000.0,
    taxAmount: 13500.0,
    totalAmount: 88500.0,
    date: '2026-11-23T10:00:00.000Z',
    isFavorite: false,
  );

  final sampleInvoice = InvoiceModel(
    id: 'inv_001',
    invoiceId: 'I/26-27/0001',
    vendorCompanyId: 'comp_1',
    vendorCompanyName: 'KrishTech Computers',
    customerName: 'Acme Mega Corp',
    customerPhone: '9876543210',
    customerEmail: 'finance@acme.com',
    customerAddress: 'MG Road, Bangalore',
    customerGstNo: '29BBBBB1111B1Z2',
    items: [
      DocumentItem(
        product: 'Enterprise Cloud Server',
        price: 80000.0,
        qty: 1.0,
        gst: 18.0,
        unit: 'Pcs',
        hsn: '847150',
      ),
    ],
    subtotal: 80000.0,
    taxAmount: 14400.0,
    totalAmount: 94400.0,
    status: 'Paid',
    date: '2026-11-23T10:00:00.000Z',
    isFavorite: false,
  );

  group('PDF Service Download and Share Tests', () {
    test('generateQuotationPdf generates non-empty valid PDF bytes with details', () async {
      final bytes = await PdfService.generateQuotationPdf(sampleQuotation);
      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(1000));
      // PDF header verification
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    });

    test('generateInvoicePdf generates non-empty valid PDF bytes with details', () async {
      final bytes = await PdfService.generateInvoicePdf(sampleInvoice);
      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(1000));
      // PDF header verification
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    });

    test('downloadQuotation saves PDF file to local device storage without sharing', () async {
      final path = await PdfService.downloadQuotation(sampleQuotation);
      expect(path, isNotNull);
      final savedFile = File(path!);
      expect(savedFile.existsSync(), isTrue);
      expect(savedFile.lengthSync(), greaterThan(1000));
      expect(path, contains('quotation-E2611001.pdf'));
    });

    test('downloadInvoice saves PDF file to local device storage without sharing', () async {
      final path = await PdfService.downloadInvoice(sampleInvoice);
      expect(path, isNotNull);
      final savedFile = File(path!);
      expect(savedFile.existsSync(), isTrue);
      expect(savedFile.lengthSync(), greaterThan(1000));
      expect(path, contains('invoice-I-26-27-0001.pdf'));
    });

    test('shareQuotation and shareInvoice execute without error', () async {
      expect(PdfService.shareQuotation(sampleQuotation), completes);
      expect(PdfService.shareInvoice(sampleInvoice), completes);
    });
  });

  group('Estimation Page (QuotationsScreen) Button Mapping Tests', () {
    testWidgets('Download button on Estimation Card invokes download and saves file', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quotationProvider.overrideWith(
              () => MockQuotationNotifier([sampleQuotation]),
            ),
          ],
          child: const MaterialApp(
            home: QuotationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the Download PDF button on the card (printer icon / tooltip Download PDF)
      final downloadBtn = find.byTooltip('Download PDF');
      expect(downloadBtn, findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(downloadBtn);
        await Future.delayed(const Duration(milliseconds: 500));
      });
      // Allow SnackBar entrance animation to run
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify that download confirmation SnackBar is displayed
      expect(find.textContaining('Estimation saved to'), findsOneWidget);
    });

    testWidgets('Share button on Estimation Card invokes share interface', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quotationProvider.overrideWith(
              () => MockQuotationNotifier([sampleQuotation]),
            ),
          ],
          child: const MaterialApp(
            home: QuotationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareBtn = find.byTooltip('Share Quote');
      expect(shareBtn, findsOneWidget);

      await tester.tap(shareBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      // Completes successfully
    });

    testWidgets('Estimation Preview Modal has Download PDF and Share Quote buttons with correct actions', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quotationProvider.overrideWith(
              () => MockQuotationNotifier([sampleQuotation]),
            ),
          ],
          child: const MaterialApp(
            home: QuotationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Preview button
      final previewBtn = find.byTooltip('Preview Estimate');
      await tester.tap(previewBtn);
      await tester.pumpAndSettle();

      // Verify buttons in the modal
      final downloadModalBtn = find.widgetWithText(OutlinedButton, 'Download PDF');
      final shareModalBtn = find.widgetWithText(ElevatedButton, 'Share Quote');
      expect(downloadModalBtn, findsOneWidget);
      expect(shareModalBtn, findsOneWidget);

      // Tap Download PDF
      await tester.runAsync(() async {
        await tester.tap(downloadModalBtn);
        await Future.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Estimation saved to'), findsOneWidget);
    });
  });

  group('Invoice Page (InvoicesScreen) Button Mapping Tests', () {
    testWidgets('Download button on Invoice Card invokes download and saves file', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            invoiceProvider.overrideWith(
              () => MockInvoiceNotifier([sampleInvoice]),
            ),
          ],
          child: const MaterialApp(
            home: InvoicesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find Download PDF button on invoice card
      final downloadBtn = find.byTooltip('Download PDF');
      expect(downloadBtn, findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(downloadBtn);
        await Future.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify that download confirmation SnackBar is displayed
      expect(find.textContaining('Invoice saved to'), findsOneWidget);
    });

    testWidgets('Share button on Invoice Card invokes share interface', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            invoiceProvider.overrideWith(
              () => MockInvoiceNotifier([sampleInvoice]),
            ),
          ],
          child: const MaterialApp(
            home: InvoicesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final shareBtn = find.byTooltip('Share Invoice');
      expect(shareBtn, findsOneWidget);

      await tester.tap(shareBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('Invoice Preview Modal has Download PDF and Share Invoice buttons with correct actions', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            invoiceProvider.overrideWith(
              () => MockInvoiceNotifier([sampleInvoice]),
            ),
          ],
          child: const MaterialApp(
            home: InvoicesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Preview button
      final previewBtn = find.byTooltip('Preview Invoice');
      await tester.tap(previewBtn);
      await tester.pumpAndSettle();

      // Verify buttons in the modal
      final downloadModalBtn = find.widgetWithText(OutlinedButton, 'Download PDF');
      final shareModalBtn = find.widgetWithText(ElevatedButton, 'Share Invoice');
      expect(downloadModalBtn, findsOneWidget);
      expect(shareModalBtn, findsOneWidget);

      // Tap Download PDF
      await tester.runAsync(() async {
        await tester.tap(downloadModalBtn);
        await Future.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Invoice saved to'), findsOneWidget);
    });
  });
}
