import 'dart:math' show min;

import 'model.dart';

// The earliest batch already booked on an oven. Dishes at the same
// temperature may overlap until the oven must change for the next batch.
typedef _Batch = ({int temp, int start, int until});
typedef _Booking = ({int oven, int finish});

Map<Dish, _Booking> _bookOvens(List<Dish> dishes, Kitchen kitchen) {
  final ovens = List<_Batch?>.filled(kitchen.ovens, null);
  final bookings = <Dish, _Booking>{};
  var best = <Dish, _Booking>{};
  var bestWait = double.infinity;

  // Work backwards from serving, trying shorter jobs nearest the deadline.
  // Bound the search so large menus stay interactive even with conflicts.
  var budget = 5000;
  dishes.sort((a, b) => (a.cook + a.rest).compareTo(b.cook + b.rest));

  void search(int wait) {
    if (bookings.length == dishes.length) {
      best = Map.of(bookings);
      bestWait = wait.toDouble();
      return;
    }
    for (final dish in dishes) {
      if (bookings.containsKey(dish)) continue;

      // Prefer sharing, then spare capacity, then a temperature change.
      // All unused ovens are interchangeable, so only try one of them.
      final temp = kitchen.unit.degrees(dish.temp);
      final spare = ovens.indexOf(null);
      final choices = [
        for (final (i, batch) in ovens.indexed)
          if (batch?.temp == temp) i,
        if (spare >= 0) spare,
        for (final (i, batch) in ovens.indexed)
          if (batch != null && batch.temp != temp) i,
      ];
      for (final i in choices) {
        if (bestWait == 0 || budget <= 0) return;
        final previous = ovens[i];
        final share = previous != null && previous.temp == temp;
        final until = previous == null
            ? 0
            : share
            ? previous.until
            : previous.start - kitchen.change;
        final finish = min(-dish.rest, until);
        final totalWait = wait - finish - dish.rest;
        if (totalWait >= bestWait) continue;

        budget--;
        final start = finish - dish.cook;
        ovens[i] = (
          temp: temp,
          start: share ? min(previous.start, start) : start,
          until: until,
        );
        bookings[dish] = (oven: i + 1, finish: finish);
        search(totalWait);
        bookings.remove(dish);
        ovens[i] = previous;
      }
    }
  }

  search(0);
  return best;
}

// At an oven handover, take food out before changing temperature or
// putting more food in. Serve only after the last dishes are finished.
const _order = [
  Phase.finish,
  Phase.rested,
  Phase.preheat,
  Phase.change,
  Phase.prep,
  Phase.cook,
  Phase.serve,
];

Plan schedule(List<Dish> dishes, Kitchen kitchen) {
  if (dishes.isEmpty) return const Plan();
  final baking = dishes.where((dish) => dish.method == Method.oven).toList();
  if (baking.isNotEmpty && kitchen.ovens == 0) {
    return const Plan(
      error:
          'Add an oven in settings or change the cooking method for oven dishes.',
    );
  }
  final bookings = _bookOvens(baking, kitchen);
  final steps = <Step>[];
  final waits = <({Dish dish, int minutes})>[];
  for (final dish in dishes) {
    final booking = bookings[dish];
    final finish = booking?.finish ?? -dish.rest;
    final start = finish - dish.cook;
    final temp = dish.method.hasHeat ? dish.temp : null;

    if (dish.prep > 0) {
      steps.add(
        Step(
          id: '${dish.id}:prep',
          phase: Phase.prep,
          dish: dish,
          offset: start - dish.prep,
          duration: dish.prep,
        ),
      );
    }
    if (dish.cook > 0) {
      steps.add(
        Step(
          id: '${dish.id}:cook',
          phase: Phase.cook,
          dish: dish,
          offset: start,
          duration: dish.cook,
          oven: booking?.oven,
          temp: temp,
        ),
      );
    }
    steps.add(
      Step(
        id: '${dish.id}:finish',
        phase: Phase.finish,
        dish: dish,
        offset: finish,
        duration: dish.rest,
        oven: booking?.oven,
        temp: temp,
      ),
    );
    if (dish.rest > 0) {
      steps.add(
        Step(
          id: '${dish.id}:rested',
          phase: Phase.rested,
          dish: dish,
          offset: finish + dish.rest,
        ),
      );
    }
    if (finish + dish.rest < 0) {
      waits.add((dish: dish, minutes: -finish - dish.rest));
    }
  }

  final temperatures = <int, int>{};
  final starts = steps.where((s) => s.phase == Phase.cook).toList()
    ..sort((a, b) => a.offset.compareTo(b.offset));
  for (final step in starts) {
    final oven = step.oven;
    if (oven == null) continue;
    final degrees = kitchen.unit.degrees(step.temp!);
    if (temperatures[oven] == degrees) continue;

    final change = temperatures.containsKey(oven);
    final phase = change ? Phase.change : Phase.preheat;
    final duration = change ? kitchen.change : kitchen.preheat;
    if (duration > 0 || change) {
      steps.add(
        Step(
          id: '${step.id}:${phase.name}',
          phase: phase,
          oven: oven,
          temp: step.temp,
          offset: step.offset - duration,
          duration: duration,
        ),
      );
    }
    temperatures[oven] = degrees;
  }

  steps.add(const Step(id: 'serve', phase: Phase.serve, offset: 0));
  steps.sort((a, b) {
    final byTime = a.offset.compareTo(b.offset);
    return byTime != 0
        ? byTime
        : _order.indexOf(a.phase).compareTo(_order.indexOf(b.phase));
  });
  return Plan(steps: steps, waits: waits, minutes: -steps.first.offset);
}
