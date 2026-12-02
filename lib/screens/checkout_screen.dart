import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../models/order_model.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/order_provider.dart';
import '../services/api_config.dart';
import '../services/razorpay_web.dart';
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
    await _verifyAndComplete(
      pendingOrder,
      response.paymentId ?? '',
      response.signature ?? '',
    );
  }

  Future<void> _verifyAndComplete(
    OrderModel pendingOrder,
    String paymentId,
    String signature,
  ) async {
    if (!mounted) return;
    final orderProvider = context.read<OrderProvider>();
    final cart = context.read<CartProvider>();

    final confirmedOrder = await orderProvider.verifyPaymentAndConfirm(
      pendingOrder: pendingOrder,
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
    await _recordFailure(
      pendingOrder,
      response.message ?? 'Payment cancelled or failed (${response.code}).',
    );
  }

  Future<void> _recordFailure(OrderModel pendingOrder, String reason) async {
    if (!mounted) return;
    await context.read<OrderProvider>().handlePaymentFailure(
          pendingOrder: pendingOrder,
          reason: reason,
        );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$reason Order was NOT confirmed.'),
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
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

    if (kIsWeb && isRealRazorpayOrder) {
      final opened = await openRazorpayWebCheckout(
        razorpayKeyId: pendingOrder.razorpayKeyId ?? ApiConfig.razorpayTestKey,
        amountInPaise: (pendingOrder.amount * 100).round(),
        razorpayOrderId: pendingOrder.razorpayOrderId,
        description: 'Order #${pendingOrder.orderId}',
        customerName: pendingOrder.customerName,
        customerEmail: pendingOrder.customerEmail,
        mobile: pendingOrder.mobile,
        onSuccess: (paymentId, signature) {
          _verifyAndComplete(pendingOrder, paymentId, signature);
        },
        onFailure: (reason) {
          _recordFailure(pendingOrder, reason);
        },
      );
      if (opened) return;
    }

    if (_supportsNativeRazorpaySdk && isRealRazorpayOrder) {
      try {
        _initRazorpaySdk();
        _razorpay!.open({
          'key': pendingOrder.razorpayKeyId ?? ApiConfig.razorpayTestKey,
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(20.r),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Delivery Details',
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 16.h),
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(fontSize: 15.sp),
                      decoration: InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outline, size: 20.r),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter recipient name';
                        }
                        return null;
                      },
                    ),
                    SizedBox(height: 14.h),
                    TextFormField(
                      controller: _mobileController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(fontSize: 15.sp),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Mobile Number',
                        prefixText: '+91 ',
                        prefixIcon: Icon(Icons.phone_outlined, size: 20.r),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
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
                    SizedBox(height: 14.h),
                    TextFormField(
                      controller: _addressController,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(fontSize: 15.sp),
                      decoration: InputDecoration(
                        labelText: 'Delivery Address',
                        alignLabelWithHint: true,
                        prefixIcon:
                            Icon(Icons.location_on_outlined, size: 20.r),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 8) {
                          return 'Please enter a complete delivery address';
                        }
                        return null;
                      },
                    ),
                    SizedBox(height: 14.h),
                    TextFormField(
                      controller: _pincodeController,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      style: TextStyle(fontSize: 15.sp),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Pincode',
                        prefixIcon: Icon(Icons.pin_drop_outlined, size: 20.r),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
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
                    SizedBox(height: 22.h),
                    Card(
                      color: colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14.r),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(16.r),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Order Summary',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 10.h),
                            ...cart.items.map(
                              (item) => Padding(
                                padding: EdgeInsets.symmetric(vertical: 3.h),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${item.food.name} × ${item.quantity}',
                                        style: TextStyle(fontSize: 14.sp),
                                      ),
                                    ),
                                    Text(
                                      '₹${item.totalPrice.toStringAsFixed(0)}',
                                      style: TextStyle(fontSize: 14.sp),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Divider(height: 20.h),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Subtotal',
                                    style: TextStyle(fontSize: 14.sp)),
                                Text('₹${cart.subtotal.toStringAsFixed(0)}',
                                    style: TextStyle(fontSize: 14.sp)),
                              ],
                            ),
                            SizedBox(height: 4.h),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Delivery Fee',
                                    style: TextStyle(fontSize: 14.sp)),
                                Text(
                                  cart.deliveryFee == 0
                                      ? 'FREE'
                                      : '₹${cart.deliveryFee.toStringAsFixed(0)}',
                                  style: TextStyle(fontSize: 14.sp),
                                ),
                              ],
                            ),
                            Divider(height: 20.h),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Order Total',
                                  style: TextStyle(
                                    fontSize: 17.sp,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '₹${cart.total.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontSize: 18.sp,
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
                    SizedBox(height: 22.h),
                    SizedBox(
                      height: 50.h.clamp(46, 58),
                      child: FilledButton.icon(
                        onPressed: orderProvider.isProcessingPayment
                            ? null
                            : _proceedToPayment,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                        ),
                        icon: orderProvider.isProcessingPayment
                            ? SizedBox(
                                width: 20.r,
                                height: 20.r,
                                child: const CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(Icons.payment, size: 20.r),
                        label: Text(
                          orderProvider.isProcessingPayment
                              ? 'Creating Order...'
                              : 'Proceed to Payment (₹${cart.total.toStringAsFixed(0)})',
                          style: TextStyle(
                            fontSize: 15.sp,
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
        ),
      ),
    );
  }
}
