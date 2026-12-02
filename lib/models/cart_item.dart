import 'food_item.dart';

class CartItem {
  final FoodItem food;
  final int quantity;

  const CartItem({
    required this.food,
    required this.quantity,
  });

  double get totalPrice => food.price * quantity;

  CartItem copyWith({
    FoodItem? food,
    int? quantity,
  }) {
    return CartItem(
      food: food ?? this.food,
      quantity: quantity ?? this.quantity,
    );
  }

  Map<String, dynamic> toOrderItemJson() {
    return {
      'food_id': food.id,
      'name': food.name,
      'price': food.price,
      'quantity': quantity,
      'total': totalPrice,
    };
  }
}

