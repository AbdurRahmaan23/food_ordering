import 'package:flutter/foundation.dart';

import '../models/user_model.dart';
import '../services/api_service.dart';
import '../services/fcm_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider(this._apiService);

  final ApiService _apiService;

  UserModel? _user;
  bool _isLoading = false;
  String? _errorMessage;

  UserModel? get user => _user;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _user != null;
  String get apiModeLabel => _apiService.activeTransportLabel;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final deviceToken = await FcmService.instance.getDeviceToken();
      final loggedInUser = await _apiService.login(
        email: email.trim(),
        password: password,
        fcmToken: deviceToken,
      );
      _user = loggedInUser.copyWith(fcmToken: deviceToken);
      _apiService.setAuthToken(loggedInUser.token);
      await _syncFcmTokenSafely(loggedInUser.id, deviceToken);
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Unable to sign in right now. Please try again.';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final deviceToken = await FcmService.instance.getDeviceToken();
      await _apiService.register(
        name: name.trim(),
        email: email.trim(),
        phone: phone.trim(),
        password: password,
        fcmToken: deviceToken,
      );
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Unable to register right now. Please try again.';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<void> _syncFcmTokenSafely(String userId, String fcmToken) async {
    try {
      await _apiService.saveFcmToken(userId: userId, fcmToken: fcmToken);
    } on Object {
      // Non-fatal if token endpoint is temporarily unavailable
    }
  }

  void logout() {
    _user = null;
    _errorMessage = null;
    _apiService.setAuthToken(null);
    notifyListeners();
  }
}

