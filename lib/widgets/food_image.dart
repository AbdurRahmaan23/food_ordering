import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

class FoodImage extends StatelessWidget {
  const FoodImage({
    super.key,
    required this.imageUrl,
    required this.foodName,
    this.width,
    this.height,
    this.borderRadius = 12,
  });

  final String imageUrl;
  final String foodName;
  final double? width;
  final double? height;
  final double borderRadius;

  IconData _iconForFood(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('burger')) return Icons.lunch_dining;
    if (lower.contains('pizza')) return Icons.local_pizza;
    if (lower.contains('roll')) return Icons.bakery_dining;
    if (lower.contains('thali')) return Icons.rice_bowl;
    return Icons.restaurant_menu;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    Widget fallback() {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colorScheme.primaryContainer,
              colorScheme.secondaryContainer,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(
            _iconForFood(foodName),
            size: (height != null && height! < 80) ? 26.r : 38.r,
            color: colorScheme.primary,
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius.r),
      child: imageUrl.isEmpty
          ? fallback()
          : Image.network(
              imageUrl,
              width: width,
              height: height,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return SizedBox(
                  width: width,
                  height: height,
                  child: fallback(),
                );
              },
              errorBuilder: (context, error, stackTrace) => fallback(),
            ),
    );
  }
}
