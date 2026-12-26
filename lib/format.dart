import 'model.dart';

String uid() => DateTime.now().microsecondsSinceEpoch.toString();
String _pad(int n) => n.toString().padLeft(2, '0');
String time(DateTime date) =>
    '${date.hour % 12 == 0 ? 12 : date.hour % 12}:${_pad(date.minute)} ${date.hour < 12 ? 'AM' : 'PM'}';
String day(DateTime date) {
  final today = DateTime.now();
  final delta = DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return switch (delta) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ =>
      '${months[date.month - 1]} ${date.day}${date.year == today.year ? '' : ' ${date.year}'}',
  };
}

String duration(int n) =>
    n < 60 ? '$n min' : '${n ~/ 60}h${n % 60 == 0 ? '' : ' ${n % 60}m'}';
String temperature(double celsius, Unit unit) =>
    '${unit.degrees(celsius)}°${unit.label}';
String methodName(Method method) => method.label;
String countdown(Duration remaining) {
  final seconds = (remaining.inMilliseconds / 1000).ceil().clamp(0, 999999999);
  return '${seconds ~/ 3600}:${_pad(seconds ~/ 60 % 60)}:${_pad(seconds % 60)}';
}

DateTime nextDinner() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 18, 30);
  return today.difference(now).inMinutes >= 105
      ? today
      : DateTime(now.year, now.month, now.day + 1, 18, 30);
}

Meal example() => Meal(
  id: uid(),
  name: 'Sunday Roast',
  serve: nextDinner(),
  dishes: const [
    Dish(
      id: 'chicken',
      name: 'Roast chicken',
      method: Method.oven,
      temp: 200,
      cook: 75,
      rest: 15,
      prep: 0,
    ),
    Dish(
      id: 'potatoes',
      name: 'Roast potatoes',
      method: Method.oven,
      temp: 200,
      cook: 55,
      rest: 0,
      prep: 0,
    ),
    Dish(
      id: 'carrots',
      name: 'Glazed carrots',
      method: Method.stovetop,
      temp: 0,
      cook: 20,
      rest: 0,
      prep: 0,
    ),
    Dish(
      id: 'beans',
      name: 'Green beans',
      method: Method.stovetop,
      temp: 0,
      cook: 10,
      rest: 0,
      prep: 0,
    ),
  ],
);
String instruction(Step step, Kitchen kitchen) {
  final dish = step.dish;
  final oven = kitchen.ovens > 1 ? 'oven ${step.oven}' : 'oven';
  final heat = temperature(step.temp ?? 0, kitchen.unit);
  if (step.phase == Phase.preheat) return 'Preheat $oven to $heat';
  if (step.phase == Phase.change) return 'Set $oven to $heat';
  if (dish == null) return 'Ready to serve!';
  final method = dish.method;
  final appliance = method == Method.oven ? oven : method.label.toLowerCase();
  final surface = method == Method.stovetop || method == Method.grill;
  final name = dish.name;
  switch (step.phase) {
    case Phase.prep:
      return 'Prep $name';
    case Phase.cook:
      final action = method == Method.oven ? 'Put' : 'Start';
      final temp =
          method.hasHeat && (method != Method.oven || kitchen.preheat == 0)
          ? ' at $heat'
          : '';
      return '$action $name ${surface ? 'on' : 'in'} the $appliance$temp';
    case Phase.rested:
      return '$name finished resting';
    case Phase.finish:
      if (method == Method.noCook) {
        return dish.rest > 0 ? 'Rest $name' : '$name is ready';
      }
      return 'Take $name ${surface ? 'off' : 'out of'} the $appliance${dish.rest > 0 ? ' to rest' : ''}';
    default:
      return 'Ready to serve!';
  }
}

DateTime at(Meal meal, Step step) =>
    meal.serve.add(Duration(minutes: step.offset));
