import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_ordering/main.dart';
import 'package:food_ordering/models/food_item.dart';
import 'package:food_ordering/providers/cart_provider.dart';
import 'package:food_ordering/services/api_service.dart';
import 'package:food_ordering/services/dummy_http_client.dart';

void main() {
  group('CartProvider unit tests', () {
    test('adds items, updates quantities, computes subtotal and total', () {
      final cart = CartProvider();
      const burger = FoodItem(
        id: 'FOOD101',
        name: 'Paneer Burger',
        description: 'Crispy paneer burger',
        price: 149,
        imageUrl: '',
        category: 'Burgers',
      );
      const pizza = FoodItem(
        id: 'FOOD102',
        name: 'Veg Pizza',
        description: 'Cheesy veg pizza',
        price: 249,
        imageUrl: '',
        category: 'Pizza',
      );

      expect(cart.isEmpty, isTrue);
      expect(cart.total, 0);

      cart.addToCart(burger);
      expect(cart.totalQuantity, 1);
      expect(cart.subtotal, 149);
      expect(cart.deliveryFee, CartProvider.standardDeliveryFee);
      expect(cart.total, 179);

      cart.incrementQuantity('FOOD101');
      expect(cart.quantityOf('FOOD101'), 2);
      expect(cart.subtotal, 298);
      expect(cart.deliveryFee, CartProvider.standardDeliveryFee);

      cart.addToCart(pizza);
      expect(cart.subtotal, 547);
      expect(cart.deliveryFee, 0);
      expect(cart.total, 547);

      cart.decrementQuantity('FOOD101');
      expect(cart.quantityOf('FOOD101'), 1);

      cart.removeItem('FOOD101');
      expect(cart.quantityOf('FOOD101'), 0);
      expect(cart.uniqueItemCount, 1);

      cart.clearCart();
      expect(cart.isEmpty, isTrue);
    });
  });

  group('FoodOrderingApp end-to-end with Provider & Dummy API', () {
    testWidgets('login, load foods from dummy API, add to cart, checkout & confirm',
        (WidgetTester tester) async {
      final apiService = ApiService(
        dummyClient: DummyHttpClient(simulatedLatency: Duration.zero),
        preferDummyApi: true,
      );

      await tester.pumpWidget(FoodOrderingApp(apiService: apiService));
      await tester.pumpAndSettle();

      // Starts on LoginScreen
      expect(find.text('Welcome Back'), findsOneWidget);
      await tester.tap(find.text('Use Demo Account'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();

      // HomeScreen fetches foods from dummy REST API
      expect(find.text('Paneer Burger'), findsOneWidget);
      expect(find.text('Veg Pizza'), findsOneWidget);
      expect(find.text('Paneer Roll'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Veg Thali'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Veg Thali'), findsOneWidget);

      // Scroll back to top and add Paneer Burger to cart
      await tester.scrollUntilVisible(
        find.text('Paneer Burger'),
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Add to Cart').first);
      await tester.pumpAndSettle();

      expect(find.text('View Cart'), findsOneWidget);
      await tester.tap(find.text('View Cart'));
      await tester.pumpAndSettle();

      // CartScreen shows subtotal & total
      expect(find.text('My Cart'), findsOneWidget);
      expect(find.text('Subtotal'), findsOneWidget);
      expect(find.text('₹149'), findsWidgets);

      await tester.tap(find.text('Proceed to Checkout'));
      await tester.pumpAndSettle();

      // CheckoutScreen: enter address & pincode
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Delivery Address'),
        '42 MG Road, Bengaluru',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Pincode'),
        '560001',
      );

      await tester.ensureVisible(find.textContaining('Proceed to Payment'));
      await tester.tap(find.textContaining('Proceed to Payment'));
      await tester.pumpAndSettle();

      // Razorpay Test Mode sheet appears
      expect(find.text('Razorpay Checkout (Test Mode)'), findsOneWidget);
      await tester.tap(find.textContaining('Test Success'));
      await tester.pumpAndSettle();

      // Order Confirmation screen after verification
      expect(find.text('Order #ORD1001 Confirmed!'), findsOneWidget);
      expect(find.text('PAID'), findsOneWidget);
      expect(find.text('CONFIRMED'), findsOneWidget);

      // Navigate to My Orders
      await tester.tap(find.text('View My Orders'));
      await tester.pumpAndSettle();

      expect(find.text('My Orders'), findsOneWidget);
      expect(find.text('Order #ORD1001'), findsOneWidget);
    });
  });
}
