import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_links/app_links.dart';

import 'package:renote_mobile/services/app_links_service.dart';
import 'package:renote_mobile/services/auth_service.dart';
import 'package:renote_mobile/services/storage_service.dart';
import 'package:renote_mobile/providers/auth_provider.dart';
import 'package:renote_mobile/core/constants/api_constants.dart';

class MockAppLinks implements AppLinks {
  final StreamController<Uri> _uriController = StreamController<Uri>.broadcast();
  Uri? initialUriToReturn;

  @override
  Stream<Uri> get uriLinkStream => _uriController.stream;

  @override
  Stream<String> get stringLinkStream => _uriController.stream.map((u) => u.toString());

  @override
  Future<Uri?> getInitialLink() async => initialUriToReturn;

  @override
  Future<String?> getInitialLinkString() async => initialUriToReturn?.toString();

  @override
  Future<Uri?> getLatestLink() async => initialUriToReturn;

  @override
  Future<String?> getLatestLinkString() async => initialUriToReturn?.toString();

  void emitUri(Uri uri) {
    _uriController.add(uri);
  }

  void dispose() {
    _uriController.close();
  }
}

String createMockJwt({DateTime? expiresAt, Map<String, dynamic>? customClaims}) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final expTime = expiresAt ?? DateTime.now().add(const Duration(days: 7));
  final payload = base64Url.encode(utf8.encode(jsonEncode({
    'sub': '12345',
    'exp': expTime.millisecondsSinceEpoch ~/ 1000,
    ...?customClaims,
  })));
  const signature = 'mockSignatureString';
  return '$header.$payload.$signature';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppLinksService service;
  late MockAppLinks mockAppLinks;
  late ProviderContainer container;
  String? navigatedRoute;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService().init();
    await StorageService().clearAll();

    navigatedRoute = null;
    service = AppLinksService();
    service.onNavigate = (route) {
      navigatedRoute = route;
    };
    mockAppLinks = MockAppLinks();
    container = ProviderContainer();
    service.setProviderContainer(container);
    service.resetForTesting();
    AppLinksService.lastDiagnosticMessage.value = null;
  });

  tearDown(() {
    service.dispose();
    mockAppLinks.dispose();
    container.dispose();
  });

  group('Google OAuth Callback Link Validation Tests', () {
    test('isOAuthCallback returns true for expected HTTPS callback URL', () {
      final validUri = Uri.parse(
        'https://renote.co.in/pages/Oauth?token=test_jwt_token&refreshToken=test_refresh&authId=auth_123&firstName=John&lastName=Doe&email=john@example.com&phoneNumber=9876543210',
      );
      expect(service.isOAuthCallback(validUri), isTrue);
    });

    test('isOAuthCallback returns true for custom scheme renote://oauth', () {
      final customSchemeUri = Uri.parse(
        'renote://oauth?token=test_jwt_token&authId=auth_123',
      );
      expect(service.isOAuthCallback(customSchemeUri), isTrue);
    });

    test('isOAuthCallback returns false for unrelated domains or paths', () {
      expect(service.isOAuthCallback(Uri.parse('https://renote.co.in/dashboard')), isFalse);
      expect(service.isOAuthCallback(Uri.parse('https://example.com/pages/Oauth')), isFalse);
      expect(service.isOAuthCallback(Uri.parse('http://insecure.renote.co.in/pages/Oauth')), isFalse);
      expect(service.isOAuthCallback(Uri.parse('renote://settings')), isFalse);
    });
  });

  group('Token Structure & Server Verification Flow Tests', () {
    test('Rejects invalid token format without modifying storage or session', () async {
      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: 'not_a_valid_jwt_token',
        authId: 'auth_123',
        email: 'test@example.com',
      );

      expect(success, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
      expect(StorageService().isLoggedIn(), isFalse);
    });

    test('Rejects expired JWT token without modifying storage or session', () async {
      final expiredToken = createMockJwt(
        expiresAt: DateTime.now().subtract(const Duration(hours: 2)),
      );

      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: expiredToken,
        authId: 'auth_123',
        email: 'test@example.com',
      );

      expect(success, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
    });

    test('Rejects login when server POST /api/users/create-user returns 401 Unauthorized', () async {
      final validJwt = createMockJwt();

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == ApiConstants.createUserOAuth) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: 401,
                    data: {'message': 'Unauthorized OAuth token'},
                  ),
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: validJwt,
        authId: 'auth_123',
        email: 'test@example.com',
      );

      expect(success, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
      expect(StorageService().isLoggedIn(), isFalse);
    });

    test('Rejects login when server POST /api/users/create-user response is missing user_id', () async {
      final validJwt = createMockJwt();

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == ApiConstants.createUserOAuth) {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {'success': false, 'message': 'Missing user identifier'},
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: validJwt,
        authId: 'auth_123',
        email: 'test@example.com',
      );

      expect(success, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
    });

    test('Rejects login when network error occurs during OAuth verification', () async {
      final validJwt = createMockJwt();

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == ApiConstants.createUserOAuth) {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.connectionTimeout,
                  message: 'Connection timed out',
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: validJwt,
        authId: 'auth_123',
        email: 'test@example.com',
      );

      expect(success, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
    });

    test('Successfully registers/verifies with POST /api/users/create-user, saves storage, and updates AuthProvider', () async {
      final validJwt = createMockJwt(customClaims: {'roleCode': 'ENTERPRISE_USER'});

      RequestOptions? interceptedOptions;

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == ApiConstants.createUserOAuth) {
              interceptedOptions = options;
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'user_id': 'db_user_uuid_789',
                    'email': 'verified@renote.in',
                    'phoneNumber': '9876543210',
                    'firstName': 'VerifiedFirst',
                    'lastName': 'VerifiedLast',
                    'profilePic': 'https://renote.co.in/avatar.png',
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      final notifier = container.read(authProvider.notifier);
      final success = await notifier.loginWithOAuth(
        token: validJwt,
        authId: 'oauth_auth_id_001',
        email: 'verified@renote.in',
        firstName: 'VerifiedFirst',
        lastName: 'VerifiedLast',
        phoneNumber: '9876543210',
      );

      expect(success, isTrue);

      // Verify request payload and headers sent to POST /api/users/create-user
      expect(interceptedOptions, isNotNull);
      expect(interceptedOptions!.method, 'POST');
      expect(interceptedOptions!.headers['Authorization'], 'Bearer $validJwt');
      final payload = interceptedOptions!.data as Map<String, dynamic>;
      expect(payload['authId'], 'oauth_auth_id_001');
      expect(payload['firstName'], 'VerifiedFirst');
      expect(payload['lastName'], 'VerifiedLast');
      expect(payload['email'], 'verified@renote.in');
      expect(payload['phoneNumber'], '9876543210');

      // Verify AuthProvider state
      final authState = container.read(authProvider);
      expect(authState.isLoggedIn, isTrue);
      expect(authState.user?.id, 'db_user_uuid_789');
      expect(authState.user?.email, 'verified@renote.in');
      expect(authState.user?.firstName, 'VerifiedFirst');
      expect(authState.user?.role, 'ENTERPRISE_USER');

      // Verify StorageService
      expect(await StorageService().getAccessToken(), validJwt);
      expect(await StorageService().getRefreshToken(), isNull); // Safely absent, not invented
      expect(StorageService().getAuthId(), 'oauth_auth_id_001');
      expect(StorageService().getUserId(), 'db_user_uuid_789');
      expect(StorageService().getEmail(), 'verified@renote.in');
      expect(StorageService().getRole(), 'ENTERPRISE_USER');
      expect(StorageService().isLoggedIn(), isTrue);
    });
  });

  group('AppLinksService Callback Reception & Duplicate Prevention Tests', () {
    test('Ignores duplicate invocation of the same callback URI', () async {
      final validJwt = createMockJwt();
      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'user_id': 'user_single_123',
                  'email': 'user@example.com',
                  'firstName': 'User',
                },
              ),
            );
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      final callbackUri = Uri.parse(
        'https://renote.co.in/pages/Oauth?token=$validJwt&authId=auth_test_1&email=user@example.com',
      );

      // First call processes successfully
      final firstResult = await service.handleIncomingUri(callbackUri);
      expect(firstResult, isTrue);
      expect(navigatedRoute, '/dashboard');

      // Second identical call is recognized as duplicate and ignored
      final secondResult = await service.handleIncomingUri(callbackUri);
      expect(secondResult, isFalse);
    });

    test('Safely extracts parameters without leaking secret tokens in diagnostics', () async {
      final secretToken = createMockJwt();
      final callbackUri = Uri.parse(
        'https://renote.co.in/pages/Oauth?token=$secretToken&authId=id_secret&email=safe@renote.in&firstName=Safe&phoneNumber=9998887770',
      );

      final mockDio = Dio();
      mockDio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'user_id': 'id_secret', 'email': 'safe@renote.in'},
              ),
            );
          },
        ),
      );
      AuthService().setDioForTesting(mockDio);

      await service.handleIncomingUri(callbackUri);

      final diag = AppLinksService.lastDiagnosticMessage.value;
      expect(diag, isNotNull);
      expect(diag, contains('https://renote.co.in/pages/Oauth'));
      expect(diag, contains('token'));
      expect(diag, contains('phoneNumber'));
      expect(diag, isNot(contains(secretToken))); // MUST NOT leak token
    });

    test('Handles OAuth error callback without login attempt', () async {
      final errorUri = Uri.parse(
        'https://renote.co.in/pages/Oauth?error=access_denied',
      );

      final result = await service.handleIncomingUri(errorUri);
      expect(result, isFalse);
      expect(container.read(authProvider).isLoggedIn, isFalse);
      expect(await StorageService().getAccessToken(), isNull);
    });
  });
}
