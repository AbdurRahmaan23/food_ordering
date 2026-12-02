import 'dart:convert';

import 'package:http/http.dart' as http;

class _DummyUserRecord {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String password;
  final String? fcmToken;

  const _DummyUserRecord({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
    this.fcmToken,
  });

  _DummyUserRecord copyWith({String? fcmToken}) {
    return _DummyUserRecord(
      id: id,
      name: name,
      email: email,
      phone: phone,
      password: password,
      fcmToken: fcmToken ?? this.fcmToken,
    );
  }

  Map<String, dynamic> toPublicJson(String token) {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'fcm_token': fcmToken,
      'token': token,
    };
  }
}

/// Stateful in-app dummy REST API implemented as an [http.BaseClient].
/// Mirrors the exact request/response contract of `backend/server.js`.
class DummyHttpClient extends http.BaseClient {
  DummyHttpClient({
    this.simulatedLatency = const Duration(milliseconds: 250),
  });

  final Duration simulatedLatency;

  int _userSeq = 2;
  int _orderSeq = 1001;

  final List<_DummyUserRecord> _users = [
    const _DummyUserRecord(
      id: 'USR1001',
      name: 'Demo Customer',
      email: 'demo@foodapp.com',
      phone: '9876543210',
      password: 'password123',
    ),
  ];

  final List<Map<String, dynamic>> _foods = [
    {
      'id': 'FOOD101',
      'name': 'Paneer Burger',
      'description':
          'Crispy spiced paneer patty with fresh lettuce, cheese slice, and mint mayo in a toasted bun.',
      'price': 149,
      'image_url':
          'https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&fit=crop&w=600&q=80',
      'category': 'Burgers',
      'is_veg': true,
      'rating': 4.6,
    },
    {
      'id': 'FOOD102',
      'name': 'Veg Pizza',
      'description':
          'Hand-tossed crust loaded with mozzarella, bell peppers, olives, sweet corn, and basil marinara.',
      'price': 249,
      'image_url':
          'https://images.unsplash.com/photo-1513104890138-7c749659a591?auto=format&fit=crop&w=600&q=80',
      'category': 'Pizza',
      'is_veg': true,
      'rating': 4.8,
    },
    {
      'id': 'FOOD103',
      'name': 'Paneer Roll',
      'description':
          'Smoky tandoori paneer cubes, crunchy onions, and tangy green chutney wrapped in flaky paratha.',
      'price': 129,
      'image_url':
          'https://images.unsplash.com/photo-1626700051175-6818013e1d4f?auto=format&fit=crop&w=600&q=80',
      'category': 'Rolls',
      'is_veg': true,
      'rating': 4.5,
    },
    {
      'id': 'FOOD104',
      'name': 'Veg Thali',
      'description':
          'Complete Indian platter with paneer butter masala, dal tadka, jeera rice, 2 rotis, raita, and sweet.',
      'price': 199,
      'image_url':
          'https://images.unsplash.com/photo-1546833999-b9f581a1996d?auto=format&fit=crop&w=600&q=80',
      'category': 'Thali',
      'is_veg': true,
      'rating': 4.7,
    },
  ];

  final List<Map<String, dynamic>> _orders = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }

    final path = request.url.path.replaceAll(RegExp(r'/+$'), '');
    final method = request.method.toUpperCase();
    final bodyBytes = await request.finalize().toBytes();
    final bodyText = utf8.decode(bodyBytes);
    final payload = bodyText.trim().isNotEmpty
        ? jsonDecode(bodyText) as Map<String, dynamic>
        : <String, dynamic>{};

    if (method == 'GET' && (path.isEmpty || path == '/api')) {
      return _jsonResponse(200, {
        'success': true,
        'service': 'dummy-food-ordering-api',
        'counts': {
          'users': _users.length,
          'foods': _foods.length,
          'orders': _orders.length,
        },
      });
    }
    if (method == 'POST' && path.endsWith('/auth/register')) {
      return _handleRegister(payload);
    }
    if (method == 'POST' && path.endsWith('/auth/login')) {
      return _handleLogin(payload);
    }
    if (method == 'POST' && path.endsWith('/users/fcm-token')) {
      return _handleSaveFcmToken(payload);
    }
    if (method == 'GET' && path.endsWith('/foods')) {
      return _jsonResponse(200, {'success': true, 'items': _foods});
    }
    if (method == 'POST' && path.endsWith('/orders/create')) {
      return _handleCreateOrder(payload);
    }
    if (method == 'POST' && path.endsWith('/orders/verify')) {
      return _handleVerifyPayment(payload);
    }
    if (method == 'POST' && path.endsWith('/orders/fail')) {
      return _handleFailPayment(payload);
    }
    if (method == 'GET' && path.endsWith('/orders')) {
      final userId = request.url.queryParameters['user_id'];
      final filtered = userId == null || userId.isEmpty
          ? _orders
          : _orders.where((o) => o['user_id'] == userId).toList();
      return _jsonResponse(200, {
        'success': true,
        'orders': filtered.reversed.toList(),
      });
    }
    if (method == 'GET' && path.contains('/orders/')) {
      final orderId = path.split('/').last;
      final found = _orders.where((o) => o['order_id'] == orderId).toList();
      if (found.isEmpty) {
        return _jsonResponse(404, {'success': false, 'message': 'Order not found'});
      }
      return _jsonResponse(200, {'success': true, 'order': found.first});
    }

    return _jsonResponse(404, {
      'success': false,
      'message': 'Dummy endpoint not found: $method $path',
    });
  }

  http.StreamedResponse _handleRegister(Map<String, dynamic> body) {
    final name = (body['name'] ?? '').toString().trim();
    final email = (body['email'] ?? '').toString().trim().toLowerCase();
    final phone = (body['phone'] ?? '').toString().trim();
    final password = (body['password'] ?? '').toString();

    if (name.isEmpty || email.isEmpty || phone.isEmpty || password.length < 6) {
      return _jsonResponse(400, {
        'success': false,
        'message': 'All registration fields are required (min 6 char password).',
      });
    }

    final exists = _users.any((u) => u.email.toLowerCase() == email);
    if (exists) {
      return _jsonResponse(409, {
        'success': false,
        'message': 'An account with this email already exists.',
      });
    }

    final newUser = _DummyUserRecord(
      id: 'USR${1000 + _userSeq++}',
      name: name,
      email: email,
      phone: phone,
      password: password,
      fcmToken: body['fcm_token']?.toString(),
    );
    _users.add(newUser);
    final token = 'dummy_jwt_${newUser.id}_${DateTime.now().millisecondsSinceEpoch}';

    return _jsonResponse(201, {
      'success': true,
      'message': 'Registration successful',
      'user': newUser.toPublicJson(token),
    });
  }

  http.StreamedResponse _handleLogin(Map<String, dynamic> body) {
    final email = (body['email'] ?? '').toString().trim().toLowerCase();
    final password = (body['password'] ?? '').toString();
    final incomingFcm = body['fcm_token']?.toString();

    final index = _users.indexWhere(
      (u) => u.email.toLowerCase() == email && u.password == password,
    );

    if (index == -1) {
      return _jsonResponse(401, {
        'success': false,
        'message': 'Invalid email or password.',
      });
    }

    if (incomingFcm != null && incomingFcm.isNotEmpty) {
      _users[index] = _users[index].copyWith(fcmToken: incomingFcm);
    }

    final user = _users[index];
    final token = 'dummy_jwt_${user.id}_${DateTime.now().millisecondsSinceEpoch}';
    return _jsonResponse(200, {
      'success': true,
      'message': 'Login successful',
      'user': user.toPublicJson(token),
    });
  }

  http.StreamedResponse _handleSaveFcmToken(Map<String, dynamic> body) {
    final userId = (body['user_id'] ?? '').toString().trim();
    final fcmToken = (body['fcm_token'] ?? '').toString().trim();
    if (userId.isEmpty || fcmToken.isEmpty) {
      return _jsonResponse(400, {
        'success': false,
        'message': 'user_id and fcm_token are required.',
      });
    }
    final index = _users.indexWhere((u) => u.id == userId);
    if (index == -1) {
      return _jsonResponse(404, {
        'success': false,
        'message': 'User $userId not found.',
      });
    }
    _users[index] = _users[index].copyWith(fcmToken: fcmToken);
    return _jsonResponse(200, {
      'success': true,
      'message': 'FCM token saved.',
      'user_id': userId,
      'fcm_token': fcmToken,
    });
  }

  http.StreamedResponse _handleCreateOrder(Map<String, dynamic> body) {
    final orderId = 'ORD${_orderSeq++}';
    final razorpayOrderId =
        'order_rzp_${DateTime.now().millisecondsSinceEpoch}';

    final order = <String, dynamic>{
      'order_id': orderId,
      'user_id': (body['user_id'] ?? 'USR1001').toString(),
      'razorpay_order_id': razorpayOrderId,
      'payment_id': null,
      'subtotal': body['subtotal'] ?? body['amount'] ?? 0,
      'delivery_fee': body['delivery_fee'] ?? 0,
      'amount': body['amount'] ?? 0,
      'payment_status': 'PENDING',
      'order_status': 'CREATED',
      'customer_name': (body['customer_name'] ?? '').toString(),
      'customer_email': (body['customer_email'] ?? '').toString(),
      'mobile': (body['mobile'] ?? '').toString(),
      'address': (body['address'] ?? '').toString(),
      'pincode': (body['pincode'] ?? '').toString(),
      'items': (body['items'] as List<dynamic>?) ?? const [],
      'email_notification_sent': false,
      'push_notification': null,
      'created_at': DateTime.now().toIso8601String(),
    };

    _orders.add(order);

    return _jsonResponse(201, {
      'success': true,
      'order': order,
    });
  }

  http.StreamedResponse _handleVerifyPayment(Map<String, dynamic> body) {
    final orderId = (body['order_id'] ?? '').toString();
    final paymentId = (body['payment_id'] ?? '').toString();
    final signature = (body['signature'] ?? '').toString();

    final index = _orders.indexWhere((o) => o['order_id'] == orderId);
    if (index == -1) {
      return _jsonResponse(404, {
        'success': false,
        'message': 'Order $orderId not found.',
      });
    }

    if (paymentId.isEmpty || signature.isEmpty) {
      return _jsonResponse(400, {
        'success': false,
        'message': 'Payment verification failed: missing payment_id or signature.',
      });
    }

    final existing = Map<String, dynamic>.from(_orders[index]);
    existing['payment_id'] = paymentId;
    existing['payment_status'] = 'PAID';
    existing['order_status'] = 'CONFIRMED';
    existing['email_notification_sent'] = true;
    existing['push_notification'] = {
      'title': 'Order Confirmed',
      'body': 'Order Confirmed — Your order #$orderId has been confirmed.',
    };
    _orders[index] = existing;

    return _jsonResponse(200, {
      'success': true,
      'message': 'Payment verified & order confirmed.',
      'order': existing,
    });
  }

  http.StreamedResponse _handleFailPayment(Map<String, dynamic> body) {
    final orderId = (body['order_id'] ?? '').toString();
    final index = _orders.indexWhere((o) => o['order_id'] == orderId);
    if (index != -1) {
      final existing = Map<String, dynamic>.from(_orders[index]);
      existing['payment_status'] = 'FAILED';
      existing['order_status'] = 'CANCELLED';
      _orders[index] = existing;
      return _jsonResponse(200, {'success': true, 'order': existing});
    }
    return _jsonResponse(404, {'success': false, 'message': 'Order not found'});
  }

  http.StreamedResponse _jsonResponse(
    int statusCode,
    Map<String, dynamic> data,
  ) {
    final encoded = utf8.encode(jsonEncode(data));
    return http.StreamedResponse(
      Stream<List<int>>.value(encoded),
      statusCode,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}

