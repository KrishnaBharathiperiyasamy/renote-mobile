import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../core/constants/app_colors.dart';
import '../core/routing/app_router.dart';

/// Dedicated service to handle incoming deep links and OAuth callbacks.
class AppLinksService {
  static final AppLinksService _instance = AppLinksService._internal();
  factory AppLinksService() => _instance;
  AppLinksService._internal();

  /// Global key for displaying diagnostic messages and SnackBars across routes.
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  AppLinks? _appLinks;
  StreamSubscription<Uri>? _sub;

  /// Holds the last received diagnostic message for UI or testing inspection.
  static final ValueNotifier<String?> lastDiagnosticMessage =
      ValueNotifier<String?>(null);

  bool _initialized = false;
  ProviderContainer? _container;
  String? _lastProcessedUriString;
  bool _isProcessingCallback = false;

  /// Navigation delegate, defaults to [AppRouter.router.go]. Can be mocked or observed in tests.
  void Function(String route)? onNavigate = (route) => AppRouter.router.go(route);

  /// Sets the Riverpod [ProviderContainer] for state dispatch.
  void setProviderContainer(ProviderContainer container) {
    _container = container;
  }

  /// Resets processed URI tracker for testing.
  void resetForTesting() {
    _lastProcessedUriString = null;
    _isProcessingCallback = false;
  }

  /// Allows injecting a mock [AppLinks] instance during testing.
  void setAppLinksForTesting(AppLinks appLinks) {
    _appLinks = appLinks;
  }

  /// Initializes deep-link reception for both cold-start and warm-running app states.
  Future<void> init({AppLinks? customAppLinks}) async {
    if (_initialized && customAppLinks == null) return;
    _appLinks = customAppLinks ?? _appLinks ?? AppLinks();
    _initialized = true;

    // 1. Listen for incoming links while app is running in foreground or background
    _sub?.cancel();
    _sub = _appLinks!.uriLinkStream.listen(
      (uri) {
        handleIncomingUri(uri);
      },
      onError: (err) {
        debugPrint('[AppLinksService] Error in uriLinkStream: $err');
      },
    );

    // 2. Process initial link if app was cold-launched via deep link
    try {
      final initialUri = await _appLinks!.getInitialLink();
      if (initialUri != null) {
        handleIncomingUri(initialUri);
      }
    } catch (e) {
      debugPrint('[AppLinksService] Error fetching initial link: $e');
    }
  }

  /// Validates whether the incoming URI matches the expected OAuth callback.
  bool isOAuthCallback(Uri uri) {
    // 1. Match HTTPS callback: https://renote.co.in/pages/Oauth
    final isHttps = uri.scheme.toLowerCase() == 'https' &&
        uri.host.toLowerCase() == 'renote.co.in' &&
        (uri.path == '/pages/Oauth' ||
            uri.path.startsWith('/pages/Oauth') ||
            uri.path.toLowerCase().startsWith('/pages/oauth'));

    if (isHttps) return true;

    // 2. Match Custom Scheme callback: renote://oauth
    final isCustomScheme = uri.scheme.toLowerCase() == 'renote' &&
        uri.host.toLowerCase() == 'oauth';

    return isCustomScheme;
  }

  /// Processes the received URI, logging metadata safely and showing diagnostics.
  Future<bool> handleIncomingUri(Uri uri) async {
    if (!isOAuthCallback(uri)) {
      debugPrint('[AppLinksService] Non-OAuth URI received (ignored): $uri');
      return false;
    }

    final uriString = uri.toString();
    if (_isProcessingCallback || _lastProcessedUriString == uriString) {
      debugPrint('[AppLinksService] Duplicate or in-flight callback detected, skipping.');
      return false;
    }

    // Safely extract parameter names ONLY — NEVER log token values
    final paramNames = uri.queryParameters.keys.toList();
    final scheme = uri.scheme;
    final host = uri.host;
    final path = uri.path;

    debugPrint('====================================================');
    debugPrint('[AppLinksService] OAuth Callback Received!');
    debugPrint('[AppLinksService] Scheme: $scheme');
    debugPrint('[AppLinksService] Host: $host');
    debugPrint('[AppLinksService] Path: $path');
    debugPrint('[AppLinksService] Parameter Names: $paramNames');
    debugPrint('====================================================');

    final diagnosticInfo =
        'OAuth Callback Received: $scheme://$host$path\nParameters: [${paramNames.join(', ')}]';
    lastDiagnosticMessage.value = diagnosticInfo;

    // 1. Check for OAuth error parameter
    final errorParam = uri.queryParameters['error'];
    if (errorParam != null && errorParam.isNotEmpty) {
      _showErrorAndRedirect('Google Sign-In was cancelled or failed: $errorParam');
      return false;
    }

    // 2. Extract callback values safely (NEVER print token to logs or diagnostics)
    final token = uri.queryParameters['token'];
    final authId = uri.queryParameters['authId'];
    final email = uri.queryParameters['email'];
    final firstName = uri.queryParameters['firstName'];
    final lastName = uri.queryParameters['lastName'];
    final phoneNumber = uri.queryParameters['phoneNumber'] ??
        uri.queryParameters['phone'] ??
        uri.queryParameters['mobile'];

    if (token == null || token.isEmpty || authId == null || authId.isEmpty) {
      _showErrorAndRedirect('Authentication failed: Missing token or identifier from broker.');
      return false;
    }

    _isProcessingCallback = true;
    try {
      final notifier = _container?.read(authProvider.notifier);
      if (notifier == null) {
        debugPrint('[AppLinksService] AuthProvider container unavailable.');
        _showErrorAndRedirect('Authentication error: Application state unavailable.');
        return false;
      }

      final success = await notifier.loginWithOAuth(
        token: token,
        authId: authId,
        email: email,
        firstName: firstName,
        lastName: lastName,
        phoneNumber: phoneNumber,
      );

      if (success) {
        _lastProcessedUriString = uriString;
        onNavigate?.call('/dashboard');
        _showSnackBarWhenReady(
          const SnackBar(
            content: Text('Login Successful! Welcome to ReNote 🎉'),
            backgroundColor: AppColors.success,
          ),
        );
        return true;
      } else {
        final errorMsg = _container?.read(authProvider).errorMessage ??
            'Authentication failed: Credentials could not be verified.';
        _showErrorAndRedirect(errorMsg);
        return false;
      }
    } catch (e) {
      _showErrorAndRedirect('Authentication error: $e');
      return false;
    } finally {
      _isProcessingCallback = false;
    }
  }

  void _showErrorAndRedirect(String message) {
    onNavigate?.call('/login');
    _showSnackBarWhenReady(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  void _showSnackBarWhenReady(SnackBar snackBar, {int retries = 5}) {
    final state = scaffoldMessengerKey.currentState;
    if (state != null) {
      state.removeCurrentSnackBar();
      state.showSnackBar(snackBar);
    } else if (retries > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showSnackBarWhenReady(snackBar, retries: retries - 1);
      });
    }
  }

  /// Disposes stream subscription.
  void dispose() {
    _sub?.cancel();
    _sub = null;
    _initialized = false;
    _lastProcessedUriString = null;
    _isProcessingCallback = false;
  }
}
