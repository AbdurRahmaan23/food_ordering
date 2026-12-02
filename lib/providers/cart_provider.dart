import 'package:flutter/foundation.dart';

import '../models/cart_item.dart';
import '../models/food_item.dart';

class CartProvider extends ChangeNotifier {
  final Map<String, CartItem> _items = {};

  /// Flat delivery fee applied when cart is non-empty and subtotal < 299.
  static const double freeDeliveryThreshold = 299;
  static const double standardDeliveryFee = 30;

  Map<String, CartItem> get itemsMap => Map.unmodifiable(_items);
  List<CartItem> get items => _items.values.toList(growable: false);

  bool get isEmpty => _items.isEmpty;
  int get uniqueItemCount => _items.length;

  int get totalQuantity =>
      _items.values.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal =>
      _items.values.fold(0.0, (sum, item) => sum + item.totalPrice);

  double get deliveryFee {
    if (_items.isEmpty) return 0;
    return subtotal >= freeDeliveryThreshold ? 0 : standardDeliveryFee;
  }

  double get total => subtotal + deliveryFee;

  int quantityOf(String foodId) => _items[foodId]?.quantity ?? 0;

  void addToCart(FoodItem food) {
    final existing = _items[food.id];
    if (existing != null) {
      _items[food.id] = existing.copyWith(quantity: existing.quantity + 1);
    } else {
      _items[food.id] = CartItem(food: food, quantity: 1);
    }
    notifyListeners();
  }

  void incrementQuantity(String foodId) {
    final existing = _items[foodId];
    if (existing == null) return;
    _items[foodId] = existing.copyWith(quantity: existing.quantity + 1);
    notifyListeners();
  }

  void decrementQuantity(String foodId) {
    final existing = _items[foodId];
    if (existing == null) return;
    if (existing.quantity <= 1) {
      _items.remove(foodId);
    } else {
      _items[foodId] = existing.copyWith(quantity: existing.quantity - 1);
    }
    notifyListeners();
  }

  void removeItem(String foodId) {
    if (_items.remove(foodId) != null) {
      notifyListeners();
    }
  }

  void clearCart() {
    if (_items.isEmpty) return;
    _items.clear();
    notifyListeners();
  }
}

