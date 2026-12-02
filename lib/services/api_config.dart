import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api';
    }
    return 'http://localhost:3000/api';
  }

  /// Test-mode Razorpay key identifier (never store Key Secret in client apps).
  static const String razorpayTestKey = 'rzp_test_YAZLh21TJ1Cfwx';

  /// Short timeout when probing a local backend before falling back to the
  /// in-app dummy REST API transport.
  static const Duration liveProbeTimeout = Duration(seconds: 2);
}

