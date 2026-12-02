import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';

import '../models/food_item.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/food_provider.dart';
import '../providers/order_provider.dart';
import '../widgets/food_image.dart';
import 'cart_screen.dart';
import 'orders_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<FoodProvider>().fetchFoods();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showNotificationsSheet(BuildContext context) {
    final notifications = context.read<OrderProvider>().notifications;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        if (notifications.isEmpty) {
          return Padding(
            padding: EdgeInsets.all(24.r),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.notifications_none, size: 42.r),
                SizedBox(height: 12.h),
                Text(
                  'No push notifications yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16.sp,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  'Order confirmation notifications will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.sp),
                ),
                SizedBox(height: 16.h),
              ],
            ),
          );
        }
        return ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 24.h),
          itemCount: notifications.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, index) {
            final n = notifications[index];
            return ListTile(
              leading: CircleAvatar(
                backgroundColor:
                    Theme.of(context).colorScheme.primaryContainer,
                child: Icon(
                  Icons.notifications_active,
                  size: 20.r,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text(
                n.title,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.sp),
              ),
              subtitle: Text(n.body, style: TextStyle(fontSize: 13.sp)),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final foodProvider = context.watch<FoodProvider>();
    final cart = context.watch<CartProvider>();
    final orderProvider = context.watch<OrderProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('FreshBites', style: TextStyle(fontSize: 19.sp)),
            Text(
              'Hi, ${auth.user?.name ?? 'Guest'} • ${foodProvider.apiModeLabel}',
              style: TextStyle(
                fontSize: 11.sp,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => _showNotificationsSheet(context),
            icon: Badge(
              isLabelVisible: orderProvider.notifications.isNotEmpty,
              label: Text('${orderProvider.notifications.length}'),
              child: Icon(Icons.notifications_outlined, size: 22.r),
            ),
          ),
          IconButton(
            tooltip: 'My Orders',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const OrdersScreen()),
              );
            },
            icon: Icon(Icons.receipt_long_outlined, size: 22.r),
          ),
          IconButton(
            tooltip: 'Cart',
            onPressed: () {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const CartScreen()),
              );
            },
            icon: Badge(
              isLabelVisible: cart.totalQuantity > 0,
              label: Text('${cart.totalQuantity}'),
              child: Icon(Icons.shopping_cart_outlined, size: 22.r),
            ),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () {
              cart.clearCart();
              auth.logout();
            },
            icon: Icon(Icons.logout, size: 22.r),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 8.h),
            child: TextField(
              controller: _searchController,
              onChanged: foodProvider.setSearchQuery,
              style: TextStyle(fontSize: 14.sp),
              decoration: InputDecoration(
                hintText: 'Search Paneer Burger, Pizza, Thali...',
                prefixIcon: Icon(Icons.search, size: 20.r),
                suffixIcon: foodProvider.searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear, size: 18.r),
                        onPressed: () {
                          _searchController.clear();
                          foodProvider.setSearchQuery('');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                contentPadding: EdgeInsets.symmetric(vertical: 12.h),
              ),
            ),
          ),
          if (foodProvider.categories.length > 1)
            SizedBox(
              height: 44.h.clamp(38, 52),
              child: ListView.separated(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                scrollDirection: Axis.horizontal,
                itemCount: foodProvider.categories.length,
                separatorBuilder: (_, _) => SizedBox(width: 8.w),
                itemBuilder: (context, index) {
                  final category = foodProvider.categories[index];
                  final selected = foodProvider.selectedCategory == category;
                  return FilterChip(
                    label: Text(category, style: TextStyle(fontSize: 13.sp)),
                    selected: selected,
                    onSelected: (_) => foodProvider.setCategory(category),
                  );
                },
              ),
            ),
          SizedBox(height: 6.h),
          Expanded(
            child: _buildFoodList(context, foodProvider, cart),
          ),
        ],
      ),
      bottomNavigationBar: cart.totalQuantity > 0
          ? SafeArea(
              child: Container(
                margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
                padding:
                    EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  borderRadius: BorderRadius.circular(16.r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${cart.totalQuantity} ${cart.totalQuantity == 1 ? 'item' : 'items'} in cart',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12.sp,
                            ),
                          ),
                          Text(
                            'Total: ₹${cart.total.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const CartScreen(),
                          ),
                        );
                      },
                      icon: Icon(Icons.shopping_bag_outlined, size: 18.r),
                      label: Text(
                        'View Cart',
                        style: TextStyle(fontSize: 14.sp),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildFoodList(
    BuildContext context,
    FoodProvider foodProvider,
    CartProvider cart,
  ) {
    if (foodProvider.isLoading && foodProvider.allItems.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (foodProvider.errorMessage != null && foodProvider.allItems.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24.r),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 52.r,
                color: Theme.of(context).colorScheme.error,
              ),
              SizedBox(height: 12.h),
              Text(
                foodProvider.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14.sp),
              ),
              SizedBox(height: 16.h),
              FilledButton.icon(
                onPressed: () => foodProvider.fetchFoods(forceRefresh: true),
                icon: Icon(Icons.refresh, size: 18.r),
                label: Text('Retry', style: TextStyle(fontSize: 14.sp)),
              ),
            ],
          ),
        ),
      );
    }

    final items = foodProvider.filteredItems;
    if (items.isEmpty) {
      return Center(
        child: Text(
          'No matching dishes found.',
          style: TextStyle(fontSize: 15.sp),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => foodProvider.fetchFoods(forceRefresh: true),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          if (!isWide) {
            return ListView.separated(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 24.h),
              itemCount: items.length,
              separatorBuilder: (_, _) => SizedBox(height: 12.h),
              itemBuilder: (context, index) => _buildCardFor(items[index], cart),
            );
          }

          final crossAxisCount = constraints.maxWidth >= 1100 ? 3 : 2;
          return GridView.builder(
            padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 24.h),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 14.r,
              mainAxisSpacing: 14.r,
              mainAxisExtent: 156.r.clamp(142, 184),
            ),
            itemCount: items.length,
            itemBuilder: (context, index) => _buildCardFor(items[index], cart),
          );
        },
      ),
    );
  }

  Widget _buildCardFor(FoodItem food, CartProvider cart) {
    return _FoodCard(
      food: food,
      quantity: cart.quantityOf(food.id),
      onAdd: () {
        cart.addToCart(food);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${food.name} added to cart'),
              duration: const Duration(seconds: 1),
            ),
          );
      },
      onIncrement: () => cart.incrementQuantity(food.id),
      onDecrement: () => cart.decrementQuantity(food.id),
    );
  }
}

class _FoodCard extends StatelessWidget {
  const _FoodCard({
    required this.food,
    required this.quantity,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  final FoodItem food;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final imageSize = 92.r.clamp(78.0, 108.0);

    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
      child: Padding(
        padding: EdgeInsets.all(12.r),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FoodImage(
              imageUrl: food.imageUrl,
              foodName: food.name,
              width: imageSize,
              height: imageSize,
            ),
            SizedBox(width: 12.r),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(2.r),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: food.isVeg ? Colors.green : Colors.red,
                            width: 1.5,
                          ),
                          borderRadius: BorderRadius.circular(4.r),
                        ),
                        child: Icon(
                          Icons.circle,
                          size: 8.r,
                          color: food.isVeg ? Colors.green : Colors.red,
                        ),
                      ),
                      SizedBox(width: 6.r),
                      Expanded(
                        child: Text(
                          food.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Icon(Icons.star, size: 15.r, color: Colors.amber.shade700),
                      SizedBox(width: 2.r),
                      Text(
                        food.rating.toStringAsFixed(1),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.sp,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    food.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8.r,
                    runSpacing: 6.r,
                    children: [
                      Text(
                        '₹${food.price.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 17.sp,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      if (quantity == 0)
                        FilledButton.tonalIcon(
                          onPressed: onAdd,
                          icon: Icon(Icons.add_shopping_cart, size: 16.r),
                          label: Text(
                            'Add to Cart',
                            style: TextStyle(fontSize: 13.sp),
                          ),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(24.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: onDecrement,
                                icon: Icon(Icons.remove, size: 17.r),
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4.w),
                                child: Text(
                                  '$quantity',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14.sp,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: onIncrement,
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
          ],
        ),
      ),
    );
  }
}
