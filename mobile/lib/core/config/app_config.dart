import 'package:flutter/foundation.dart';

/// Build-time configuration (`--dart-define=KEY=value`).
class AppConfig {
  AppConfig._();

  static const String _apiBaseUrlOverride = String.fromEnvironment('API_BASE_URL');

  /// `--dart-define=DEMO_MODE=true` shows one-tap demo accounts on the login screen.
  static const bool demoMode = bool.fromEnvironment('DEMO_MODE');

  /// Backend URL. Defaults: Chrome / desktop -> localhost, Android emulator -> host loopback.
  static String get apiBaseUrl {
    if (_apiBaseUrlOverride.isNotEmpty) {
      return _apiBaseUrlOverride.replaceAll(RegExp(r'/+$'), '');
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }

  /// Turns a backend-relative path (e.g. `/static/scans/x.jpg`) into an absolute URL.
  static String resolveUrl(String url) {
    if (url.isEmpty || url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    return '$apiBaseUrl${url.startsWith('/') ? '' : '/'}$url';
  }
}
