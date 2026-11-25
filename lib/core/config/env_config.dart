import 'package:flutter/foundation.dart';
import '../../services/storage_service.dart';

enum Environment { development, production }

class EnvConfig {
  EnvConfig._();

  // Production HTTPS Endpoints (renote.co.in)
  static const String prodAuthBaseUrl = 'https://renote.co.in';
  static const String prodDataBaseUrl = 'https://renote.co.in';

  // Environment Mode: in release mode, automatically defaults to production HTTPS
  // Can also be explicitly set at compile-time via --dart-define=ENV=production / development
  static const String _envDefine = String.fromEnvironment(
    'ENV',
    defaultValue: '',
  );

  static Environment get currentEnvironment {
    if (_envDefine == 'development') {
      return Environment.development;
    }
    if (_envDefine == 'production') {
      return Environment.production;
    }
    // In local web development (localhost), default to local development backend
    // unless explicitly set to production via --dart-define=ENV=production
    if (kIsWeb) {
      return Environment.development;
    }
    if (kReleaseMode) {
      return Environment.production;
    }
    return Environment.development;
  }

  static bool get isProduction => currentEnvironment == Environment.production;

  // Development LAN/host IP
  static String get defaultDevHost {
    if (kIsWeb) return 'localhost';
    try {
      if (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        return 'localhost';
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        return '192.168.1.62';
      }
    } catch (_) {
      // Platform not supported or test environment
    }
    return 'localhost';
  }

  static String get defaultHost => defaultDevHost;

  // Active Base URLs and Host
  static String _activeHost = '';
  static String _activeAuthUrl = '';
  static String _activeDataUrl = '';

  /// Normalizes and cleans a user-provided host or IP.
  /// Handles prefixes like http://, https:// and trailing ports (:3005, :6003) or paths.
  static String sanitizeHost(String input) {
    var host = input.trim();
    host = host.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '');
    if (host.contains(':')) {
      host = host.split(':').first;
    }
    if (host.contains('/')) {
      host = host.split('/').first;
    }
    return host.trim();
  }

  /// The currently active backend host IP.
  /// Returns custom active host if set, or stored host, or default host.
  static String get currentHost {
    if (_activeHost.isNotEmpty) return _activeHost;
    final saved = StorageService().getBackendHost();
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
    return defaultHost;
  }

  static String get authBaseUrl {
    if (_activeAuthUrl.isNotEmpty) return _activeAuthUrl;
    final saved = StorageService().getBackendHost();
    if (saved != null && saved.isNotEmpty) {
      return 'http://$saved:3005';
    }
    return isProduction ? prodAuthBaseUrl : 'http://$defaultDevHost:3005';
  }

  static set authBaseUrl(String url) => _activeAuthUrl = url;

  static String get dataBaseUrl {
    if (_activeDataUrl.isNotEmpty) return _activeDataUrl;
    final saved = StorageService().getBackendHost();
    if (saved != null && saved.isNotEmpty) {
      return 'http://$saved:6003';
    }
    return isProduction ? prodDataBaseUrl : 'http://$defaultDevHost:6003';
  }

  static set dataBaseUrl(String url) => _activeDataUrl = url;

  static const String appCode = 'RENOTE';
  static const String roleCode = 'USER';

  /// Initializes the environment configuration with an optional saved host.
  /// Called during application startup after StorageService.init().
  static void init({String? savedHost}) {
    final hostToApply = (savedHost != null && savedHost.isNotEmpty)
        ? savedHost
        : StorageService().getBackendHost();

    if (hostToApply != null && hostToApply.isNotEmpty) {
      applyHost(hostToApply);
    }
  }

  /// Synchronously applies the given host to active URLs.
  static void applyHost(String host) {
    final cleanHost = sanitizeHost(host);
    _activeHost = cleanHost;
    _activeAuthUrl = 'http://$cleanHost:3005';
    _activeDataUrl = 'http://$cleanHost:6003';
  }

  /// Updates the backend host both in-memory and persistently in storage.
  static Future<void> updateHost(String newHost) async {
    final cleanHost = sanitizeHost(newHost);
    applyHost(cleanHost);
    await StorageService().saveBackendHost(cleanHost);
  }

  /// Resets to default environment and clears persistent host.
  static Future<void> resetToDefault() async {
    _activeHost = '';
    _activeAuthUrl = '';
    _activeDataUrl = '';
    await StorageService().clearBackendHost();
  }
}
