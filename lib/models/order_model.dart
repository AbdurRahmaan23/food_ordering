class OrderItemLine {
  final String foodId;
  final String name;
  final double price;
  final int quantity;
  final double total;

  const OrderItemLine({
    required this.foodId,
    required this.name,
    required this.price,
    required this.quantity,
    required this.total,
  });

  factory OrderItemLine.fromJson(Map<String, dynamic> json) {
    final price = (json['price'] as num).toDouble();
    final quantity = (json['quantity'] as num).toInt();
    return OrderItemLine(
      foodId: (json['food_id'] ?? json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      price: price,
      quantity: quantity,
      total: (json['total'] as num?)?.toDouble() ?? price * quantity,
    );
  }
}

class OrderModel {
  final String orderId;
  final String userId;
  final String razorpayOrderId;
  final String? razorpayKeyId;
  final String? paymentId;
  final double subtotal;
  final double deliveryFee;
  final double amount;
  final String paymentStatus;
  final String orderStatus;
  final String customerName;
  final String customerEmail;
  final String mobile;
  final String address;
  final String pincode;
  final List<OrderItemLine> items;
  final bool emailNotificationSent;
  final String? emailPreviewUrl;
  final String? pushNotificationTitle;
  final String? pushNotificationBody;
  final DateTime createdAt;

  const OrderModel({
    required this.orderId,
    required this.userId,
    required this.razorpayOrderId,
    this.razorpayKeyId,
    this.paymentId,
    required this.subtotal,
    required this.deliveryFee,
    required this.amount,
    required this.paymentStatus,
    required this.orderStatus,
    required this.customerName,
    required this.customerEmail,
    required this.mobile,
    required this.address,
    required this.pincode,
    required this.items,
    this.emailNotificationSent = false,
    this.emailPreviewUrl,
    this.pushNotificationTitle,
    this.pushNotificationBody,
    required this.createdAt,
  });

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? const [];
    final pushPayload = json['push_notification'] as Map<String, dynamic>?;
    return OrderModel(
      orderId: (json['order_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      razorpayOrderId: (json['razorpay_order_id'] ?? '').toString(),
      razorpayKeyId: json['razorpay_key_id']?.toString(),
      paymentId: json['payment_id']?.toString(),
      subtotal: (json['subtotal'] as num?)?.toDouble() ??
          (json['amount'] as num).toDouble(),
      deliveryFee: (json['delivery_fee'] as num?)?.toDouble() ?? 0,
      amount: (json['amount'] as num).toDouble(),
      paymentStatus: (json['payment_status'] ?? 'PENDING').toString(),
      orderStatus: (json['order_status'] ?? 'CREATED').toString(),
      customerName: (json['customer_name'] ?? '').toString(),
      customerEmail: (json['customer_email'] ?? '').toString(),
      mobile: (json['mobile'] ?? '').toString(),
      address: (json['address'] ?? '').toString(),
      pincode: (json['pincode'] ?? '').toString(),
      items: rawItems
          .map((item) => OrderItemLine.fromJson(item as Map<String, dynamic>))
          .toList(),
      emailNotificationSent: json['email_notification_sent'] as bool? ?? false,
      emailPreviewUrl: json['email_preview_url']?.toString(),
      pushNotificationTitle: pushPayload?['title']?.toString() ??
          json['push_notification_title']?.toString(),
      pushNotificationBody: pushPayload?['body']?.toString() ??
          json['push_notification_body']?.toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

