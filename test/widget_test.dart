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

    test('ApiService saves and returns fcm_token on login and fcm-token route',
        () async {
      final apiService = ApiService(
        dummyClient: DummyHttpClient(simulatedLatency: Duration.zero),
        preferDummyApi: true,
      );

      final user = await apiService.login(
        email: 'demo@foodapp.com',
        password: 'password123',
        fcmToken: 'fcm_test_token_001',
      );
      expect(user.fcmToken, 'fcm_test_token_001');

      await apiService.saveFcmToken(
        userId: user.id,
        fcmToken: 'fcm_test_token_002',
      );

      final refreshed = await apiService.login(
        email: 'demo@foodapp.com',
        password: 'password123',
      );
      expect(refreshed.fcmToken, 'fcm_test_token_002');
    });
  });

  group('FoodOrderingApp end-to-end with Provider & Dummy API', () {
    testWidgets(
        'signup redirects to login screen, then login, browse, checkout & confirm',
        (WidgetTester tester) async {
      // Simulate mobile phone viewport (390x844) matching ScreenUtil designSize.
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final apiService = ApiService(
        dummyClient: DummyHttpClient(simulatedLatency: Duration.zero),
        preferDummyApi: true,
      );

      await tester.pumpWidget(FoodOrderingApp(apiService: apiService));
      await tester.pumpAndSettle();

      // Starts on LoginScreen
      expect(find.text('Welcome Back'), findsOneWidget);

      // Navigate to SignupScreen and create a new account
      await tester.tap(find.text('Register'));
      await tester.pumpAndSettle();
      expect(find.text('Create Account'), findsWidgets);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name'),
        'Aarav Sharma',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email Address'),
        'aarav@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile Number'),
        '9876501234',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'secret123',
      );

      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create Account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
      await tester.pumpAndSettle();

      // Must return to LoginScreen (NOT auto-login to HomeScreen)
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('FreshBites'), findsNothing);

      // Login with newly created credentials
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'secret123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Login'));
      await tester.pumpAndSettle();

      // HomeScreen fetches foods from dummy REST API (and FCM token was saved)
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
      await tester.ensureVisible(find.text('View My Orders'));
      await tester.tap(find.text('View My Orders'));
      await tester.pumpAndSettle();

      expect(find.text('My Orders'), findsOneWidget);
      expect(find.text('Order #ORD1001'), findsOneWidget);
    });
  });
}
