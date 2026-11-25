import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renote_mobile/core/network/api_error_handler.dart';
import 'package:renote_mobile/features/invoices/screens/create_invoice_screen.dart';
import 'package:renote_mobile/features/quotations/screens/create_quotation_screen.dart';
import 'package:renote_mobile/providers/invoice_provider.dart';
import 'package:renote_mobile/providers/poster_provider.dart';
import 'package:renote_mobile/providers/quotation_provider.dart';

void main() {
  group('ApiErrorHandler Tests', () {
    test('extracts direct string error', () {
      expect(
        extractApiErrorMessage('Simple error string'),
        equals('Simple error string'),
      );
    });

    test('extracts message from DioException response map {"message": ...}', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/invoices'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/invoices'),
          statusCode: 400,
          data: {'message': 'Invalid company IDs or user not associated with the companies'},
        ),
      );

      final msg = extractApiErrorMessage(dioError);
      expect(
        msg,
        equals('Invalid company IDs or user not associated with the companies'),
      );
    });

    test('extracts error and details list from DioException response', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/posters'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/posters'),
          statusCode: 400,
          data: {
            'error': 'Validation failed',
            'details': ['Product image or video is required', 'Title too long'],
          },
        ),
      );

      final msg = extractApiErrorMessage(dioError);
      expect(
        msg,
        equals('Validation failed: Product image or video is required, Title too long'),
      );
    });

    test('handles 401 Unauthorized properly', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/quotations'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/quotations'),
          statusCode: 401,
          data: null,
        ),
      );

      final msg = extractApiErrorMessage(dioError);
      expect(msg, equals('Session expired or invalid login. Please sign in again.'));
    });

    test('handles connection timeout properly', () {
      final dioError = DioException(
        requestOptions: RequestOptions(path: '/api/v1/quotations'),
        type: DioExceptionType.connectionTimeout,
      );

      final msg = extractApiErrorMessage(dioError);
      expect(msg, contains('Connection timed out'));
    });
  });

  group('Provider State Error Propagation Tests', () {
    test('InvoiceState copyWith handles errorMessage correctly', () {
      final state = InvoiceState();
      expect(state.errorMessage, isNull);

      final withError = state.copyWith(errorMessage: 'Failed to create invoice');
      expect(withError.errorMessage, equals('Failed to create invoice'));

      final cleared = withError.copyWith(clearErrorMessage: true);
      expect(cleared.errorMessage, isNull);
    });

    test('QuotationState copyWith handles errorMessage correctly', () {
      final state = QuotationState();
      expect(state.errorMessage, isNull);

      final withError = state.copyWith(errorMessage: 'Failed to create quotation');
      expect(withError.errorMessage, equals('Failed to create quotation'));

      final cleared = withError.copyWith(clearErrorMessage: true);
      expect(cleared.errorMessage, isNull);
    });

    test('PosterState copyWith handles errorMessage correctly', () {
      final state = PosterState();
      expect(state.errorMessage, isNull);

      final withError = state.copyWith(errorMessage: 'Failed to save poster');
      expect(withError.errorMessage, equals('Failed to save poster'));

      final cleared = withError.copyWith(clearErrorMessage: true);
      expect(cleared.errorMessage, isNull);
    });
  });

  group('Layout & Screen Overflow Tests', () {
    testWidgets('CreateInvoiceScreen renders on 360px width without RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      FlutterErrorDetails? caughtDetails;
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        caughtDetails = details;
        originalOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = originalOnError);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: CreateInvoiceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (caughtDetails != null) {
        // ignore: avoid_print
        print('CAUGHT WIDGET: ${caughtDetails!.context} - ${caughtDetails!.summary}');
      }
      expect(caughtDetails, isNull);
    });

    testWidgets('CreateQuotationScreen renders on 360px width without RenderFlex overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: CreateQuotationScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exception = tester.takeException();
      if (exception is FlutterError) {
        // ignore: avoid_print
        print('INVOICE EXCEPTION DEEP:\n${exception.toStringDeep()}');
      }
      expect(exception, isNull);
    });
  });
}
