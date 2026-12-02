import 'package:flutter/material.dart';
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
              const Icon(Icons.notifications_active, color: Colors.white),
              const SizedBox(width: 10),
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
        20,
        20,
        20,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF072654),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.security, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Razorpay Checkout (Test Mode)',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Key: ${ApiConfig.razorpayTestKey}',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '₹${order.amount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Order ID: ${order.orderId}'),
                Text(
                  'Razorpay Order: ${order.razorpayOrderId}',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Customer: ${order.customerName} (${order.mobile})',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Select Test Payment Method',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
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
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed:
                  orderProvider.isProcessingPayment ? null : _simulateSuccess,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1A73E8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: orderProvider.isProcessingPayment
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      'Pay ₹${order.amount.toStringAsFixed(0)} via $_selectedMethod (Test Success)',
                    ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed:
                orderProvider.isProcessingPayment ? null : _simulateFailure,
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.error,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Simulate Payment Failure'),
          ),
        ],
      ),
    );
  }
}

