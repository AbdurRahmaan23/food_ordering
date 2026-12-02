import 'dart:math';

import 'package:flutter/foundation.dart';

/// Provides a device registration token to persist in the backend database.
/// Replace `_generateFallbackToken` with `FirebaseMessaging.instance.getToken()`
/// once `google-services.json` and `firebase_messaging` are configured.
class FcmService {
  FcmService._();

  static final FcmService instance = FcmService._();

  String? _cachedToken;

  Future<String> getDeviceToken() async {
    if (_cachedToken != null) return _cachedToken!;
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name;
    final rand = Random();
    final suffix = List.generate(
      16,
      (_) => rand.nextInt(16).toRadixString(16),
    ).join();
    _cachedToken = 'fcm_${platform}_$suffix';
    return _cachedToken!;
  }
}

