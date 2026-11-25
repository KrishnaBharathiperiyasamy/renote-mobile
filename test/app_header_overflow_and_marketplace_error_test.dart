import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:renote_mobile/shared/widgets/app_header.dart';
import 'package:renote_mobile/providers/auth_provider.dart';
import 'package:renote_mobile/models/user_model.dart';
import 'package:renote_mobile/providers/marketplace_provider.dart';
import 'package:renote_mobile/models/marketplace_item_model.dart';

void main() {
  group('AppHeader Responsive Layout & RenderFlex Overflow Tests', () {
    testWidgets('AppHeader renders without overflow on 360px mobile screen (Light Mode)', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _MockAuthNotifier(isLoggedIn: true)),
          ],
          child: const MaterialApp(
            themeMode: ThemeMode.light,
            home: Scaffold(
              appBar: AppHeader(),
              body: Center(child: Text('Content')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'No RenderFlex overflow should occur on 360px screen');
      expect(find.byType(AppHeader), findsOneWidget);
    });

    testWidgets('AppHeader renders without overflow on ultra-narrow 320px screen (Dark Mode)', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(() => _MockAuthNotifier(isLoggedIn: true)),
          ],
          child: MaterialApp(
            themeMode: ThemeMode.dark,
            darkTheme: ThemeData.dark(),
            home: const Scaffold(
              appBar: AppHeader(),
              body: Center(child: Text('Content')),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'No RenderFlex overflow should occur on 320px screen');
      expect(find.byType(AppHeader), findsOneWidget);
    });
  });

  group('MarketplaceState Connection Error Tests', () {
    test('MarketplaceState correctly tracks error and connection state', () {
      final state = MarketplaceState(
        items: [],
        isLoading: false,
        errorMessage: 'Unable to connect to Marketplace service.',
        hasConnectionError: true,
      );

      expect(state.hasConnectionError, isTrue);
      expect(state.errorMessage, contains('Unable to connect'));
      expect(state.items, isEmpty);

      final recovered = state.copyWith(
        items: [
          MarketplaceItemModel(
            id: 'item-1',
            title: 'Sample Product',
            price: 500,
            category: 'Electronics',
            location: 'Coimbatore',
            image: 'http://test.jpg',
            companyName: 'Test Corp',
          )
        ],
        clearError: true,
      );

      expect(recovered.hasConnectionError, isFalse);
      expect(recovered.errorMessage, isNull);
      expect(recovered.items.length, 1);
    });
  });
}

class _MockAuthNotifier extends AuthNotifier {
  final bool isLoggedIn;
  _MockAuthNotifier({required this.isLoggedIn});

  @override
  AuthState build() {
    return AuthState(
      isLoggedIn: isLoggedIn,
      user: isLoggedIn
          ? UserModel(
              id: 'test-user-1',
              email: 'krishna@renote.test',
              firstName: 'Krishna',
              lastName: 'Bharathi',
              phone: '9876543210',
            )
          : null,
    );
  }
}
