import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../models/order_model.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/order_provider.dart';
import '../services/api_config.dart';
import 'order_confirmation_screen.dart';
import 'razorpay_test_sheet.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _mobileController;
  final _addressController = TextEditingController();
  final _pincodeController = TextEditingController();

  Razorpay? _razorpay;
  OrderModel? _inFlightOrder;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    _nameController = TextEditingController(text: user?.name ?? '');
    _mobileController = TextEditingController(text: user?.phone ?? '');
  }

  @override
  void dispose() {
    _razorpay?.clear();
    _nameController.dispose();
    _mobileController.dispose();
    _addressController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  bool get _supportsNativeRazorpaySdk {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  void _initRazorpaySdk() {
    if (_razorpay != null) return;
    final rzp = Razorpay();
    rzp.on(Razorpay.EVENT_PAYMENT_SUCCESS, _onRazorpaySuccess);
    rzp.on(Razorpay.EVENT_PAYMENT_ERROR, _onRazorpayError);
    rzp.on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);
    _razorpay = rzp;
  }

  Future<void> _onRazorpaySuccess(PaymentSuccessResponse response) async {
    final pendingOrder = _inFlightOrder;
    if (!mounted || pendingOrder == null) return;

    final orderProvider = context.read<OrderProvider>();
    final cart = context.read<CartProvider>();

    final confirmedOrder = await orderProvider.verifyPaymentAndConfirm(
      pendingOrder: pendingOrder,
      paymentId: response.paymentId ?? '',
      signature: response.signature ?? '',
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
          content: Text(pushBody),
        ),
      );

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => OrderConfirmationScreen(order: confirmedOrder),
      ),
    );
  }

  Future<void> _onRazorpayError(PaymentFailureResponse response) async {
    final pendingOrder = _inFlightOrder;
    if (!mounted || pendingOrder == null) return;

    await context.read<OrderProvider>().handlePaymentFailure(
          pendingOrder: pendingOrder,
          reason: response.message ?? 'Payment cancelled or failed.',
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Payment failed (${response.code}): order was NOT confirmed.',
        ),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  void _onExternalWallet(ExternalWalletResponse response) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('External wallet: ${response.walletName}')),
    );
  }

  Future<void> _openFallbackTestSheet(OrderModel pendingOrder) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => RazorpayTestSheet(pendingOrder: pendingOrder),
    );
  }

  Future<void> _proceedToPayment() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final cart = context.read<CartProvider>();
    final orderProvider = context.read<OrderProvider>();

    if (cart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your cart is empty.')),
      );
      return;
    }

    final user = auth.user;
    final pendingOrder = await orderProvider.createOrder(
      userId: user?.id ?? 'USR1001',
      customerName: _nameController.text.trim(),
      customerEmail: user?.email ?? 'guest@foodapp.com',
      mobile: _mobileController.text.trim(),
      address: _addressController.text.trim(),
      pincode: _pincodeController.text.trim(),
      subtotal: cart.subtotal,
      deliveryFee: cart.deliveryFee,
      amount: cart.total,
      items: cart.items,
    );

    if (!mounted) return;
    if (pendingOrder == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            orderProvider.errorMessage ?? 'Failed to initialize order.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    _inFlightOrder = pendingOrder;
    final isRealRazorpayOrder =
        !pendingOrder.razorpayOrderId.startsWith('order_rzp_');

    if (_supportsNativeRazorpaySdk && isRealRazorpayOrder) {
      try {
        _initRazorpaySdk();
        _razorpay!.open({
          'key': ApiConfig.razorpayTestKey,
          'amount': (pendingOrder.amount * 100).round(),
          'name': 'FreshBites',
          'order_id': pendingOrder.razorpayOrderId,
          'description': 'Order #${pendingOrder.orderId}',
          'prefill': {
            'contact': pendingOrder.mobile,
            'email': pendingOrder.customerEmail,
          },
        });
        return;
      } on MissingPluginException {
        // Fallback to cross-platform test sheet below
      }
    }

    await _openFallbackTestSheet(pendingOrder);
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final orderProvider = context.watch<OrderProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Delivery Details',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter recipient name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _mobileController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(10),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Mobile Number',
                    prefixText: '+91 ',
                    prefixIcon: const Icon(Icons.phone_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    final mobile = value?.trim() ?? '';
                    if (mobile.isEmpty) {
                      return 'Please enter mobile number';
                    }
                    if (mobile.length != 10) {
                      return 'Enter a valid 10-digit mobile number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _addressController,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Delivery Address',
                    alignLabelWithHint: true,
                    prefixIcon: const Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length < 8) {
                      return 'Please enter a complete delivery address';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _pincodeController,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Pincode',
                    prefixIcon: const Icon(Icons.pin_drop_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    final pin = value?.trim() ?? '';
                    if (pin.isEmpty) {
                      return 'Please enter pincode';
                    }
                    if (pin.length != 6) {
                      return 'Enter a valid 6-digit pincode';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                Card(
                  color: colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Order Summary',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...cart.items.map(
                          (item) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${item.food.name} × ${item.quantity}',
                                  ),
                                ),
                                Text('₹${item.totalPrice.toStringAsFixed(0)}'),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Subtotal'),
                            Text('₹${cart.subtotal.toStringAsFixed(0)}'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Delivery Fee'),
                            Text(
                              cart.deliveryFee == 0
                                  ? 'FREE'
                                  : '₹${cart.deliveryFee.toStringAsFixed(0)}',
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Order Total',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '₹${cart.total.toStringAsFixed(0)}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: orderProvider.isProcessingPayment
                        ? null
                        : _proceedToPayment,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: orderProvider.isProcessingPayment
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.payment),
                    label: Text(
                      orderProvider.isProcessingPayment
                          ? 'Creating Order...'
                          : 'Proceed to Payment (₹${cart.total.toStringAsFixed(0)})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
