import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/cart_item.dart';
import '../models/food_item.dart';
import '../models/order_model.dart';
import '../models/user_model.dart';
import 'api_config.dart';
import 'dummy_http_client.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class ApiService {
  ApiService({
    http.Client? liveClient,
    DummyHttpClient? dummyClient,
    this.preferDummyApi = false,
  })  : _liveClient = liveClient ?? http.Client(),
        _dummyClient = dummyClient ?? DummyHttpClient();

  final http.Client _liveClient;
  final DummyHttpClient _dummyClient;

  /// When true, bypasses localhost probing and routes all REST calls directly
  /// to the in-app [DummyHttpClient].
  bool preferDummyApi;

  /// Indicates whether the most recent request was served by the in-app dummy
  /// REST API fallback (e.g. because `backend/server.js` isn't running).
  bool isUsingDummyFallback = false;

  String? _authToken;

  void setAuthToken(String? token) {
    _authToken = token;
  }

  String get activeTransportLabel =>
      (preferDummyApi || isUsingDummyFallback) ? 'Dummy REST API' : 'Live REST API';

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final base = Uri.parse('${ApiConfig.baseUrl}$path');
    if (queryParameters == null || queryParameters.isEmpty) {
      return base;
    }
    return base.replace(queryParameters: queryParameters);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_authToken != null && _authToken!.isNotEmpty)
          'Authorization': 'Bearer $_authToken',
      };

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
  }) async {
    final uri = _uri(path, queryParameters);

    Future<http.Response> sendWith(http.Client client, Uri targetUri) async {
      final encodedBody = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'GET':
          return client.get(targetUri, headers: _headers);
        case 'POST':
          return client.post(targetUri, headers: _headers, body: encodedBody);
        default:
          throw ApiException('Unsupported HTTP method: $method');
      }
    }

    http.Response response;
    if (preferDummyApi) {
      isUsingDummyFallback = true;
      response = await sendWith(_dummyClient, uri);
    } else {
      try {
        response =
            await sendWith(_liveClient, uri).timeout(ApiConfig.liveProbeTimeout);
        isUsingDummyFallback = false;
      } on Object {
        // On physical Android devices with `adb reverse tcp:3000 tcp:3000`,
        // `127.0.0.1` reaches the host while `10.0.2.2` does not.
        if (uri.host == '10.0.2.2') {
          final localhostUri = uri.replace(host: '127.0.0.1');
          try {
            response = await sendWith(_liveClient, localhostUri)
                .timeout(ApiConfig.liveProbeTimeout);
            isUsingDummyFallback = false;
            ApiConfig.customBaseUrl = 'http://127.0.0.1:3000/api';
          } on Object {
            isUsingDummyFallback = true;
            response = await sendWith(_dummyClient, uri);
          }
        } else {
          isUsingDummyFallback = true;
          response = await sendWith(_dummyClient, uri);
        }
      }
    }

    final Map<String, dynamic> decoded = response.body.trim().isNotEmpty
        ? jsonDecode(response.body) as Map<String, dynamic>
        : <String, dynamic>{};

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        (decoded['message'] ?? 'Request failed (${response.statusCode})').toString(),
        statusCode: response.statusCode,
      );
    }

    return decoded;
  }

  Future<UserModel> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? fcmToken,
  }) async {
    final json = await _request(
      'POST',
      '/auth/register',
      body: {
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
      },
    );
    return UserModel.fromJson(json['user'] as Map<String, dynamic>);
  }

  Future<UserModel> login({
    required String email,
    required String password,
    String? fcmToken,
  }) async {
    final json = await _request(
      'POST',
      '/auth/login',
      body: {
        'email': email,
        'password': password,
        if (fcmToken != null && fcmToken.isNotEmpty) 'fcm_token': fcmToken,
      },
    );
    return UserModel.fromJson(json['user'] as Map<String, dynamic>);
  }

  Future<void> saveFcmToken({
    required String userId,
    required String fcmToken,
  }) async {
    await _request(
      'POST',
      '/users/fcm-token',
      body: {
        'user_id': userId,
        'fcm_token': fcmToken,
      },
    );
  }

  Future<List<FoodItem>> fetchFoods() async {
    final json = await _request('GET', '/foods');
    final list = (json['items'] as List<dynamic>?) ?? const [];
    return list
        .map((e) => FoodItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<OrderModel> createOrder({
    required String userId,
    required String customerName,
    required String customerEmail,
    required String mobile,
    required String address,
    required String pincode,
    required double subtotal,
    required double deliveryFee,
    required double amount,
    required List<CartItem> items,
  }) async {
    final json = await _request(
      'POST',
      '/orders/create',
      body: {
        'user_id': userId,
        'customer_name': customerName,
        'customer_email': customerEmail,
        'mobile': mobile,
        'address': address,
        'pincode': pincode,
        'subtotal': subtotal,
        'delivery_fee': deliveryFee,
        'amount': amount,
        'items': items.map((e) => e.toOrderItemJson()).toList(),
      },
    );
    return OrderModel.fromJson(json['order'] as Map<String, dynamic>);
  }

  Future<OrderModel> verifyPayment({
    required String orderId,
    required String razorpayOrderId,
    required String paymentId,
    required String signature,
  }) async {
    final json = await _request(
      'POST',
      '/orders/verify',
      body: {
        'order_id': orderId,
        'razorpay_order_id': razorpayOrderId,
        'payment_id': paymentId,
        'signature': signature,
      },
    );
    return OrderModel.fromJson(json['order'] as Map<String, dynamic>);
  }

  Future<OrderModel?> markPaymentFailed({
    required String orderId,
    required String reason,
  }) async {
    try {
      final json = await _request(
        'POST',
        '/orders/fail',
        body: {
          'order_id': orderId,
          'reason': reason,
        },
      );
      return OrderModel.fromJson(json['order'] as Map<String, dynamic>);
    } on ApiException {
      return null;
    }
  }

  Future<List<OrderModel>> fetchOrders({required String userId}) async {
    final json = await _request(
      'GET',
      '/orders',
      queryParameters: {'user_id': userId},
    );
    final list = (json['orders'] as List<dynamic>?) ?? const [];
    return list
        .map((e) => OrderModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

