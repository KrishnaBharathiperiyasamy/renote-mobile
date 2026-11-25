import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renote_mobile/core/config/env_config.dart';
import 'package:renote_mobile/core/constants/api_constants.dart';
import 'package:renote_mobile/core/network/api_error_handler.dart';
import 'package:renote_mobile/features/profile/screens/settings_screen.dart';
import 'package:renote_mobile/services/auth_service.dart';
import 'package:renote_mobile/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    await EnvConfig.resetToDefault();
  });

  tearDown(() async {
    AuthService().setDioForTesting(null);
    await EnvConfig.resetToDefault();
  });

  group('Backend IP Host Sanitization Tests', () {
    test('Cleans plain IP address', () {
      expect(EnvConfig.sanitizeHost('192.168.1.62'), '192.168.1.62');
      expect(EnvConfig.sanitizeHost('  192.168.1.62  '), '192.168.1.62');
    });

    test('Strips http:// and https:// prefixes', () {
      expect(EnvConfig.sanitizeHost('http://192.168.1.62'), '192.168.1.62');
      expect(EnvConfig.sanitizeHost('https://192.168.1.62'), '192.168.1.62');
      expect(EnvConfig.sanitizeHost('HTTP://192.168.1.62'), '192.168.1.62');
    });

    test('Strips trailing ports such as :3005 or :6003', () {
      expect(EnvConfig.sanitizeHost('192.168.1.62:3005'), '192.168.1.62');
      expect(EnvConfig.sanitizeHost('http://192.168.1.62:6003'), '192.168.1.62');
    });

    test('Strips trailing slashes and paths', () {
      expect(EnvConfig.sanitizeHost('192.168.1.62/'), '192.168.1.62');
      expect(EnvConfig.sanitizeHost('http://192.168.1.62/api/'), '192.168.1.62');
    });
  });

  group('Backend IP Storage & Startup Initialization Tests', () {
    test('StorageService persists and retrieves backend host IP across instances', () async {
      final storage1 = StorageService();
      await storage1.init();
      await storage1.saveBackendHost('192.168.1.62');

      expect(storage1.getBackendHost(), '192.168.1.62');

      // Simulate cold app restart by reading directly from storage
      final storage2 = StorageService();
      await storage2.init();
      expect(storage2.getBackendHost(), '192.168.1.62');
    });

    test('EnvConfig.init() loads saved host during cold app startup sequence', () async {
      // 1. Simulate existing persisted host from previous session
      SharedPreferences.setMockInitialValues({'backend_host_ip': '192.168.1.62'});
      final storage = StorageService();
      await storage.init();

      // 2. Execute startup sequence matching main.dart
      final savedBackendHost = storage.getBackendHost();
      EnvConfig.init(savedHost: savedBackendHost);

      // 3. Verify that Auth API and Data API configurations use restored IP
      expect(EnvConfig.currentHost, '192.168.1.62');
      expect(EnvConfig.authBaseUrl, 'http://192.168.1.62:3005');
      expect(EnvConfig.dataBaseUrl, 'http://192.168.1.62:6003');
      expect(ApiConstants.login, 'http://192.168.1.62:3005/auth/login');
      expect(ApiConstants.marketplaceFeed, 'http://192.168.1.62:6003/api/marketplace/feed');
    });

    test('Terminating and reopening app preserves IP without user re-entering', () async {
      // Session 1: User saves IP in settings
      await EnvConfig.updateHost('192.168.1.100');
      expect(EnvConfig.authBaseUrl, 'http://192.168.1.100:3005');
      expect(EnvConfig.dataBaseUrl, 'http://192.168.1.100:6003');

      // Session 2: Process killed, in-memory cleared, fresh restart
      EnvConfig.applyHost(''); // wipe in-memory
      final freshStorage = StorageService();
      await freshStorage.init();
      final restoredHost = freshStorage.getBackendHost();
      EnvConfig.init(savedHost: restoredHost);

      expect(restoredHost, '192.168.1.100');
      expect(EnvConfig.currentHost, '192.168.1.100');
      expect(EnvConfig.authBaseUrl, 'http://192.168.1.100:3005');
      expect(EnvConfig.dataBaseUrl, 'http://192.168.1.100:6003');
    });

    test('StorageService.clearAll() on logout preserves configured backend host IP', () async {
      final storage = StorageService();
      await storage.init();
      await storage.saveBackendHost('192.168.1.62');
      await storage.saveTokens(accessToken: 'dummy_token');

      // User logs out or token expires
      await storage.clearAll();

      // Tokens are removed, but backend host IP is strictly preserved
      expect(await storage.getAccessToken(), isNull);
      expect(storage.getBackendHost(), '192.168.1.62');
    });
  });

  group('API Client Synchronization Tests', () {
    test('Changing IP updates both Auth API and Data API immediately without app restart', () async {
      await EnvConfig.updateHost('192.168.1.62');
      expect(ApiConstants.login, 'http://192.168.1.62:3005/auth/login');
      expect(ApiConstants.marketplaceFeed, 'http://192.168.1.62:6003/api/marketplace/feed');

      // User updates host in settings
      await EnvConfig.updateHost('192.168.1.99');

      // Both API clients and constants immediately synchronize
      expect(EnvConfig.currentHost, '192.168.1.99');
      expect(ApiConstants.login, 'http://192.168.1.99:3005/auth/login');
      expect(ApiConstants.marketplaceFeed, 'http://192.168.1.99:6003/api/marketplace/feed');
      expect(ApiConstants.getCompanies('user_1'), 'http://192.168.1.99:6003/api/companies/getAllCompanies/user_1');
    });

    test('Google OAuth endpoint remains strictly unaffected by custom backend host changes', () async {
      await EnvConfig.updateHost('192.168.1.62');

      // Google OAuth user creation MUST always target production HTTPS broker
      expect(
        ApiConstants.createUserOAuth,
        'https://renote.co.in/api/users/create-user',
      );

      await EnvConfig.updateHost('10.0.2.2');
      expect(
        ApiConstants.createUserOAuth,
        'https://renote.co.in/api/users/create-user',
      );
    });
  });

  group('Unreachable Backend Error Handling Tests', () {
    test('Unreachable backend connection produces clear error without deleting saved IP', () async {
      await EnvConfig.updateHost('192.168.1.62');

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            return handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
                message: 'Connection refused',
              ),
            );
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      try {
        await AuthService().login(
          emailOrPhone: 'tester',
          password: 'password123',
        );
        fail('Should have thrown connection error');
      } catch (e) {
        final errorMsg = e.toString();
        expect(errorMsg, contains('Unable to reach backend server'));
        expect(errorMsg, contains('192.168.1.62'));
        expect(errorMsg, contains('Settings'));
      }

      // Crucial: The saved IP is NEVER deleted or replaced with default
      expect(EnvConfig.currentHost, '192.168.1.62');
      expect(StorageService().getBackendHost(), '192.168.1.62');
    });

    test('extractApiErrorMessage produces informative backend host message on connection timeout', () {
      EnvConfig.applyHost('192.168.1.62');

      final err = DioException(
        requestOptions: RequestOptions(path: '/test'),
        type: DioExceptionType.connectionTimeout,
      );

      final msg = extractApiErrorMessage(err);
      expect(msg, contains('Connection timed out'));
      expect(msg, contains('192.168.1.62'));
    });
  });

  group('Settings Screen IP Configuration Widget Tests', () {
    testWidgets('Settings screen loads saved host IP into text field and saves new IP', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await EnvConfig.updateHost('192.168.1.62');

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify text field contains saved host IP
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);
      final textField = tester.widget<TextField>(textFieldFinder);
      expect(textField.controller?.text, '192.168.1.62');

      // 2. Change IP in text field and tap Save
      await tester.enterText(textFieldFinder, '192.168.1.75');
      final saveButtonFinder = find.widgetWithText(ElevatedButton, 'Save');
      expect(saveButtonFinder, findsOneWidget);
      await tester.tap(saveButtonFinder);
      await tester.pumpAndSettle();

      // 3. Verify new host is saved and applied immediately
      expect(EnvConfig.currentHost, '192.168.1.75');
      expect(StorageService().getBackendHost(), '192.168.1.75');
      expect(EnvConfig.authBaseUrl, 'http://192.168.1.75:3005');
      expect(EnvConfig.dataBaseUrl, 'http://192.168.1.75:6003');
      expect(find.text('Backend host saved & active: 192.168.1.75'), findsOneWidget);
    });
  });
}
