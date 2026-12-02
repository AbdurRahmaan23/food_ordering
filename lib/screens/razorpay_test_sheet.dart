import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

import '../models/order_model.dart';
import '../providers/cart_provider.dart';
import '../providers/order_provider.dart';
import '../services/api_config.dart';
import 'order_confirmation_screen.dart';

class RazorpayTestSheet extends StatefulWidget {
  const RazorpayTestSheet({
    super.key,
    required this.pendingOrder,
  });

  final OrderModel pendingOrder;

  @override
  State<RazorpayTestSheet> createState() => _RazorpayTestSheetState();
}

class _RazorpayTestSheetState extends State<RazorpayTestSheet> {
  String _selectedMethod = 'UPI';

  Future<void> _simulateSuccess() async {
    final orderProvider = context.read<OrderProvider>();
    final cart = context.read<CartProvider>();

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final paymentId = 'pay_test_$timestamp';
    final signature = 'sig_test_${widget.pendingOrder.orderId}_$timestamp';

    final confirmedOrder = await orderProvider.verifyPaymentAndConfirm(
      pendingOrder: widget.pendingOrder,
      paymentId: paymentId,
      signature: signature,
    );

    if (!mounted) return;
    if (confirmedOrder == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            orderProvider.errorMessage ?? 'Payment verification failed.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    cart.clearCart();

    final pushBody = confirmedOrder.pushNotificationBody ??
        'Order Confirmed — Your order #${confirmedOrder.orderId} has been confirmed.';

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Row(
            children: [
              Icon(Icons.notifications_active,
                  color: Colors.white, size: 20.r),
              SizedBox(width: 10.w),
              Expanded(child: Text(pushBody)),
            ],
          ),
          duration: const Duration(seconds: 4),
        ),
      );

    Navigator.of(context).pop();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => OrderConfirmationScreen(order: confirmedOrder),
      ),
    );
  }

  Future<void> _simulateFailure() async {
    final orderProvider = context.read<OrderProvider>();
    await orderProvider.handlePaymentFailure(
      pendingOrder: widget.pendingOrder,
      reason: 'Razorpay test payment cancelled/failed. Order not confirmed.',
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Payment failed — order was NOT confirmed. You can retry checkout.',
        ),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orderProvider = context.watch<OrderProvider>();
    final colorScheme = Theme.of(context).colorScheme;
    final order = widget.pendingOrder;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20.w,
        20.h,
        20.w,
        24.h + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(10.r),
                decoration: BoxDecoration(
                  color: const Color(0xFF072654),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(Icons.security, color: Colors.white, size: 22.r),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Razorpay Checkout (Test Mode)',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Key: ${order.razorpayKeyId ?? ApiConfig.razorpayTestKey}',
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '₹${order.amount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 19.sp,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),
          Container(
            padding: EdgeInsets.all(12.r),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12.r),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order ID: ${order.orderId}',
                  style: TextStyle(fontSize: 14.sp),
                ),
                Text(
                  'Razorpay Order: ${order.razorpayOrderId}',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Customer: ${order.customerName} (${order.mobile})',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          Text(
            'Select Test Payment Method',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp),
          ),
          SizedBox(height: 8.h),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'UPI', label: Text('UPI')),
              ButtonSegment(value: 'Card', label: Text('Card')),
              ButtonSegment(value: 'Netbanking', label: Text('Bank')),
            ],
            selected: {_selectedMethod},
            onSelectionChanged: orderProvider.isProcessingPayment
                ? null
                : (selection) {
                    setState(() {
                      _selectedMethod = selection.first;
                    });
                  },
          ),
          SizedBox(height: 18.h),
          SizedBox(
            height: 48.h.clamp(44, 56),
            child: FilledButton(
              onPressed:
                  orderProvider.isProcessingPayment ? null : _simulateSuccess,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1A73E8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
              child: orderProvider.isProcessingPayment
                  ? SizedBox(
                      width: 20.r,
                      height: 20.r,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Pay ₹${order.amount.toStringAsFixed(0)} via $_selectedMethod (Test Success)',
                      style: TextStyle(fontSize: 14.sp),
                    ),
            ),
          ),
          SizedBox(height: 10.h),
          OutlinedButton(
            onPressed:
                orderProvider.isProcessingPayment ? null : _simulateFailure,
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
              ),
            ),
            child: Text(
              'Simulate Payment Failure',
              style: TextStyle(fontSize: 14.sp),
            ),
          ),
        ],
      ),
    );
  }
}
