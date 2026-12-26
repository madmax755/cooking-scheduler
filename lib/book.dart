import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'format.dart';
import 'model.dart';

/// The active meal comes first. Its schedule stays locked while alerts run.
class Book {
  Book({
    required this.meals,
    this.kitchen = const Kitchen(),
    this.running = false,
    this.dismissed = 0,
  });
  final List<Meal> meals;
  final Kitchen kitchen;
  final bool running;
  final int dismissed;
  Meal get meal => meals.first;
  Book copyWith({
    List<Meal>? meals,
    Kitchen? kitchen,
    bool? running,
    int? dismissed,
  }) => Book(
    meals: meals ?? this.meals,
    kitchen: kitchen ?? this.kitchen,
    running: running ?? this.running,
    dismissed: dismissed ?? this.dismissed,
  );
  Book select(Meal meal) =>
      copyWith(meals: [meal, ...meals.where((m) => m.id != meal.id)]);
  String encode() => jsonEncode({
    'meals': meals,
    'kitchen': kitchen,
    'running': running,
    'dismissed': dismissed,
  });
  factory Book.decode(String? raw) {
    if (raw == null) return Book(meals: [example()]);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return Book(
      meals: (data['meals'] as List)
          .cast<Map<String, dynamic>>()
          .map(Meal.fromJson)
          .toList(),
      kitchen: Kitchen.fromJson(data['kitchen']),
      running: data['running'],
      dismissed: data['dismissed'],
    );
  }
}

class Storage {
  final _preferences = SharedPreferencesAsync();
  static const key = 'simmer.meals.v1';
  Future<Book> load() async => Book.decode(await _preferences.getString(key));
  Future<void> _last = Future.value();
  Future<void> write(Book book) {
    final operation = _last.then(
      (_) => _preferences.setString(key, book.encode()),
    );
    _last = operation.catchError((Object _) {});
    return operation;
  }
}
