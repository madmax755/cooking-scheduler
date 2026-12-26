enum Method {
  oven('Oven'),
  stovetop('Stovetop'),
  airFryer('Air fryer'),
  grill('Grill'),
  microwave('Microwave'),
  noCook('No cook');

  const Method(this.label);
  final String label;
  bool get hasHeat => this == oven || this == airFryer || this == grill;
}

enum Unit {
  c,
  f;

  String get label => name.toUpperCase();
  int degrees(double celsius) =>
      (this == f ? celsius * 1.8 + 32 : celsius).round();
}

enum Phase { preheat, change, prep, cook, finish, rested, serve }

class Dish {
  const Dish({
    required this.id,
    required this.name,
    required this.method,
    required this.temp,
    required this.prep,
    required this.cook,
    required this.rest,
  });

  final String id;
  final String name;
  final Method method;
  final double temp; // Celsius, irrespective of display unit.
  final int prep;
  final int cook;
  final int rest;

  Dish copyWith({
    String? id,
    String? name,
    Method? method,
    double? temp,
    int? prep,
    int? cook,
    int? rest,
  }) => Dish(
    id: id ?? this.id,
    name: name ?? this.name,
    method: method ?? this.method,
    temp: temp ?? this.temp,
    prep: prep ?? this.prep,
    cook: cook ?? this.cook,
    rest: rest ?? this.rest,
  );

  factory Dish.fromJson(Map<String, dynamic> json) => Dish(
    id: json['id'] as String,
    name: json['name'] as String,
    method: Method.values.byName(json['method'] as String),
    temp: (json['temp'] as num).toDouble(),
    prep: json['prep'] as int,
    cook: json['cook'] as int,
    rest: json['rest'] as int,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'method': method.name,
    'temp': temp,
    'prep': prep,
    'cook': cook,
    'rest': rest,
  };
}

class Meal {
  const Meal({
    required this.id,
    required this.name,
    required this.dishes,
    required this.serve,
  });

  final String id;
  final String name;
  final List<Dish> dishes;
  final DateTime serve;

  Meal copyWith({
    String? id,
    String? name,
    List<Dish>? dishes,
    DateTime? serve,
  }) => Meal(
    id: id ?? this.id,
    name: name ?? this.name,
    dishes: dishes ?? this.dishes,
    serve: serve ?? this.serve,
  );

  factory Meal.fromJson(Map<String, dynamic> json) => Meal(
    id: json['id'] as String,
    name: json['name'] as String,
    dishes: (json['dishes'] as List)
        .cast<Map<String, dynamic>>()
        .map(Dish.fromJson)
        .toList(),
    serve: DateTime.fromMillisecondsSinceEpoch(json['serve'] as int),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'dishes': dishes.map((dish) => dish.toJson()).toList(),
    'serve': serve.millisecondsSinceEpoch,
  };
}

class Kitchen {
  const Kitchen({
    this.ovens = 1,
    this.preheat = 15,
    this.change = 10,
    this.unit = Unit.c,
    this.sound = true,
  });

  final int ovens;
  final int preheat;
  final int change;
  final Unit unit;
  final bool sound;

  Kitchen copyWith({
    int? ovens,
    int? preheat,
    int? change,
    Unit? unit,
    bool? sound,
  }) => Kitchen(
    ovens: ovens ?? this.ovens,
    preheat: preheat ?? this.preheat,
    change: change ?? this.change,
    unit: unit ?? this.unit,
    sound: sound ?? this.sound,
  );

  factory Kitchen.fromJson(Map<String, dynamic> json) => Kitchen(
    ovens: json['ovens'] as int,
    preheat: json['preheat'] as int,
    change: json['change'] as int,
    unit: Unit.values.byName(json['unit'] as String),
    sound: json['sound'] as bool,
  );

  Map<String, dynamic> toJson() => {
    'ovens': ovens,
    'preheat': preheat,
    'change': change,
    'unit': unit.name,
    'sound': sound,
  };
}

class Step {
  const Step({
    required this.id,
    required this.offset,
    required this.phase,
    this.dish,
    this.duration,
    this.oven,
    this.temp,
  });

  final String id;
  final int offset; // Minutes relative to serving time.
  final Phase phase;
  final Dish? dish;
  final int? duration;
  final int? oven; // One-based for display.
  final double? temp;
}

class Plan {
  const Plan({
    this.steps = const [],
    this.minutes = 0,
    this.waits = const [],
    this.error,
  });

  final List<Step> steps;
  final int minutes;
  final List<({Dish dish, int minutes})> waits;
  final String? error;
}
