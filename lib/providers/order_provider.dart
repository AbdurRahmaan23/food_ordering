import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/order_model.dart';
import '../services/api_service.dart';

class PushNotificationMessage {
  final String title;
  final String body;
  final DateTime receivedAt;

  const PushNotificationMessage({
    required this.title,
    required this.body,
    required this.receivedAt,
  });
}

class OrderProvider extends ChangeNotifier {
  OrderProvider(this._apiService);

  final ApiService _apiService;

  List<OrderModel> _orders = [];
  bool _isLoadingOrders = false;
  bool _isProcessingPayment = false;
  String? _errorMessage;
  OrderModel? _activePendingOrder;
  OrderModel? _lastConfirmedOrder;
  final List<PushNotificationMessage> _notifications = [];

  List<OrderModel> get orders => List.unmodifiable(_orders);
  bool get isLoadingOrders => _isLoadingOrders;
  bool get isProcessingPayment => _isProcessingPayment;
  String? get errorMessage => _errorMessage;
  OrderModel? get activePendingOrder => _activePendingOrder;
  OrderModel? get lastConfirmedOrder => _lastConfirmedOrder;
  List<PushNotificationMessage> get notifications =>
      List.unmodifiable(_notifications);

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<OrderModel?> createOrder({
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
    _isProcessingPayment = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final created = await _apiService.createOrder(
        userId: userId,
        customerName: customerName,
        customerEmail: customerEmail,
        mobile: mobile,
        address: address,
        pincode: pincode,
        subtotal: subtotal,
        deliveryFee: deliveryFee,
        amount: amount,
        items: items,
      );
      _activePendingOrder = created;
      _isProcessingPayment = false;
      notifyListeners();
      return created;
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Could not create order. Please try again.';
    }

    _isProcessingPayment = false;
    notifyListeners();
    return null;
  }

  Future<OrderModel?> verifyPaymentAndConfirm({
    required OrderModel pendingOrder,
    required String paymentId,
    required String signature,
  }) async {
    _isProcessingPayment = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final confirmed = await _apiService.verifyPayment(
        orderId: pendingOrder.orderId,
        razorpayOrderId: pendingOrder.razorpayOrderId,
        paymentId: paymentId,
        signature: signature,
      );
      _activePendingOrder = null;
      _lastConfirmedOrder = confirmed;
      _upsertOrder(confirmed);

      final pushTitle = confirmed.pushNotificationTitle ?? 'Order Confirmed';
      final pushBody = confirmed.pushNotificationBody ??
          'Order Confirmed — Your order #${confirmed.orderId} has been confirmed.';
      _notifications.insert(
        0,
        PushNotificationMessage(
          title: pushTitle,
          body: pushBody,
          receivedAt: DateTime.now(),
        ),
      );

      _isProcessingPayment = false;
      notifyListeners();
      return confirmed;
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Payment verification failed.';
    }

    _isProcessingPayment = false;
    notifyListeners();
    return null;
  }

  Future<void> handlePaymentFailure({
    required OrderModel pendingOrder,
    required String reason,
  }) async {
    _isProcessingPayment = true;
    _errorMessage = reason;
    notifyListeners();

    final failedOrder = await _apiService.markPaymentFailed(
      orderId: pendingOrder.orderId,
      reason: reason,
    );
    if (failedOrder != null) {
      _upsertOrder(failedOrder);
    }
    _activePendingOrder = null;
    _isProcessingPayment = false;
    notifyListeners();
  }

  Future<void> fetchOrders({required String userId}) async {
    _isLoadingOrders = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _orders = await _apiService.fetchOrders(userId: userId);
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Unable to load order history.';
    }

    _isLoadingOrders = false;
    notifyListeners();
  }

  void _upsertOrder(OrderModel order) {
    final idx = _orders.indexWhere((o) => o.orderId == order.orderId);
    if (idx == -1) {
      _orders.insert(0, order);
    } else {
      _orders[idx] = order;
    }
  }
}

