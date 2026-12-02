import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Optional runtime override (e.g., PC LAN IP for a physical device).
  static String? customBaseUrl;

  static String get baseUrl {
    if (customBaseUrl != null && customBaseUrl!.trim().isNotEmpty) {
      return customBaseUrl!.trim();
    }
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://localhost:3000/api';
  }

  static const String _envRazorpayKey =
      String.fromEnvironment('RAZORPAY_KEY_ID');

  /// Test-mode Razorpay Key ID fallback used only if not supplied by backend
  /// `.env` via `/api/orders/create` or `--dart-define=RAZORPAY_KEY_ID=...`.
  static String get razorpayTestKey =>
      _envRazorpayKey.isNotEmpty ? _envRazorpayKey : 'rzp_test_dummy_mode';

  /// Timeout for REST requests (includes Razorpay order creation and SMTP email).
  static const Duration liveProbeTimeout = Duration(seconds: 15);
}

