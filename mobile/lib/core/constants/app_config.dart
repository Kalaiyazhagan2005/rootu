import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Centralized environment and API configuration for RootU mobile.
///
/// Priority:
/// 1. Values in `mobile/.env` (convenient local developer control)
/// 2. `--dart-define=API_BASE_URL=...` compile-time arguments
/// 3. Standard fallback: `https://api.rootu.app` (Release) or `http://127.0.0.1:3000` (Debug)
class AppConfig {
  AppConfig._();

  static String? _envValue(String key) {
    if (!dotenv.isInitialized) return null;
    final val = dotenv.env[key];
    return (val != null && val.isNotEmpty) ? val : null;
  }

  /// Root API host URL (without trailing slash).
  static String get apiBaseUrl {
    return _envValue('API_BASE_URL') ??
        const String.fromEnvironment(
          'API_BASE_URL',
          defaultValue: kReleaseMode
              ? 'https://api.rootu.app'
              : 'http://127.0.0.1:3000',
        );
  }

  /// Full endpoint for Authentication API.
  static String get authBaseUrl => '$apiBaseUrl/api/v1/auth';

  /// WebSocket URL for Realtime Gateway.
  static String get wsBaseUrl {
    return _envValue('WS_BASE_URL') ??
        const String.fromEnvironment(
          'WS_BASE_URL',
          defaultValue: kReleaseMode
              ? 'wss://realtime.rootu.app/ws'
              : 'ws://127.0.0.1:3001/ws',
        );
  }
}
