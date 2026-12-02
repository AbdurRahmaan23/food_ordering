import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

import '../providers/cart_provider.dart';
import '../widgets/food_image.dart';
import 'checkout_screen.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Cart'),
        actions: [
          if (!cart.isEmpty)
            TextButton(
              onPressed: cart.clearCart,
              child: Text('Clear', style: TextStyle(fontSize: 14.sp)),
            ),
        ],
      ),
      body: cart.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24.r),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shopping_cart_outlined,
                      size: 68.r,
                      color: colorScheme.outline,
                    ),
                    SizedBox(height: 16.h),
                    Text(
                      'Your cart is empty',
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 8.h),
                    Text(
                      'Add delicious items from the menu to get started.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(height: 20.h),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Browse Menu',
                        style: TextStyle(fontSize: 15.sp),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  children: [
                    Expanded(
                      child: ListView.separated(
                        padding: EdgeInsets.all(16.r),
                        itemCount: cart.items.length,
                        separatorBuilder: (_, _) => SizedBox(height: 12.h),
                        itemBuilder: (context, index) {
                          final cartItem = cart.items[index];
                          final food = cartItem.food;
                          final thumbSize = 68.r.clamp(56.0, 82.0);

                          return Card(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                            child: Padding(
                              padding: EdgeInsets.all(12.r),
                              child: Row(
                                children: [
                                  FoodImage(
                                    imageUrl: food.imageUrl,
                                    foodName: food.name,
                                    width: thumbSize,
                                    height: thumbSize,
                                  ),
                                  SizedBox(width: 12.r),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          food.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15.sp,
                                          ),
                                        ),
                                        SizedBox(height: 4.h),
                                        Text(
                                          '₹${food.price.toStringAsFixed(0)} each',
                                          style: TextStyle(
                                            color: colorScheme.onSurfaceVariant,
                                            fontSize: 13.sp,
                                          ),
                                        ),
                                        SizedBox(height: 4.h),
                                        Text(
                                          'Line total: ₹${cartItem.totalPrice.toStringAsFixed(0)}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.sp,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        tooltip: 'Remove item',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () =>
                                            cart.removeItem(food.id),
                                        icon: Icon(
                                          Icons.delete_outline,
                                          size: 20.r,
                                          color: colorScheme.error,
                                        ),
                                      ),
                                      Container(
                                        decoration: BoxDecoration(
                                          color: colorScheme.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(20.r),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () => cart
                                                  .decrementQuantity(food.id),
                                              icon: Icon(Icons.remove,
                                                  size: 17.r),
                                            ),
                                            Text(
                                              '${cartItem.quantity}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14.sp,
                                              ),
                                            ),
                                            IconButton(
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: () => cart
                                                  .incrementQuantity(food.id),
                                              icon: Icon(Icons.add, size: 17.r),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 22.h),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(20.r),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 10,
                            offset: const Offset(0, -2),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _SummaryRow(
                              label: 'Subtotal',
                              value: '₹${cart.subtotal.toStringAsFixed(0)}',
                            ),
                            SizedBox(height: 6.h),
                            _SummaryRow(
                              label: 'Delivery Fee',
                              value: cart.deliveryFee == 0
                                  ? 'FREE'
                                  : '₹${cart.deliveryFee.toStringAsFixed(0)}',
                              valueColor:
                                  cart.deliveryFee == 0 ? Colors.green : null,
                            ),
                            if (cart.deliveryFee > 0)
                              Padding(
                                padding: EdgeInsets.only(top: 4.h),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Free delivery on orders ₹${CartProvider.freeDeliveryThreshold.toStringAsFixed(0)}+',
                                    style: TextStyle(
                                      fontSize: 12.sp,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            Divider(height: 20.h),
                            _SummaryRow(
                              label: 'Total',
                              value: '₹${cart.total.toStringAsFixed(0)}',
                              isBold: true,
                            ),
                            SizedBox(height: 14.h),
                            SizedBox(
                              width: double.infinity,
                              height: 48.h.clamp(44, 56),
                              child: FilledButton(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const CheckoutScreen(),
                                    ),
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                ),
                                child: Text(
                                  'Proceed to Checkout',
                                  style: TextStyle(
                                    fontSize: 16.sp,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: isBold ? 18.sp : 15.sp,
      fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
      color: valueColor,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(value, style: style),
      ],
    );
  }
}
