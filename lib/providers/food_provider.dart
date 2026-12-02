import 'package:flutter/foundation.dart';

import '../models/food_item.dart';
import '../services/api_service.dart';

class FoodProvider extends ChangeNotifier {
  FoodProvider(this._apiService);

  final ApiService _apiService;

  List<FoodItem> _items = [];
  bool _isLoading = false;
  String? _errorMessage;
  String _selectedCategory = 'All';
  String _searchQuery = '';

  List<FoodItem> get allItems => List.unmodifiable(_items);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  String get apiModeLabel => _apiService.activeTransportLabel;

  List<String> get categories {
    final set = <String>{'All'};
    for (final item in _items) {
      if (item.category.isNotEmpty) {
        set.add(item.category);
      }
    }
    return set.toList();
  }

  List<FoodItem> get filteredItems {
    return _items.where((item) {
      final matchesCategory =
          _selectedCategory == 'All' || item.category == _selectedCategory;
      final q = _searchQuery.trim().toLowerCase();
      final matchesQuery = q.isEmpty ||
          item.name.toLowerCase().contains(q) ||
          item.description.toLowerCase().contains(q);
      return matchesCategory && matchesQuery;
    }).toList();
  }

  Future<void> fetchFoods({bool forceRefresh = false}) async {
    if (_isLoading) return;
    if (!forceRefresh && _items.isNotEmpty) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _items = await _apiService.fetchFoods();
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to load food items from API.';
    }

    _isLoading = false;
    notifyListeners();
  }

  void setCategory(String category) {
    if (_selectedCategory == category) return;
    _selectedCategory = category;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }
}

