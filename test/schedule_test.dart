import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:simmer/model.dart';
import 'package:simmer/schedule.dart';

const kitchen = Kitchen();

Dish dish(
  String id, {
  Method method = Method.oven,
  int cook = 30,
  int rest = 0,
  int prep = 0,
  double temp = 200,
}) => Dish(
  id: id,
  name: id,
  method: method,
  cook: cook,
  rest: rest,
  prep: prep,
  temp: temp,
);

void main() {
  test('dishes share a temperature and the oven preheats during prep', () {
    final chicken = dish('chicken', prep: 20, cook: 75, rest: 15);
    final potato = dish('potato', cook: 55);
    final plan = schedule([chicken, potato], kitchen);

    expect(plan.minutes, 110);
    expect(plan.waits, isEmpty);
    expect(plan.steps.map((s) => (s.phase, s.offset, s.duration)), [
      (Phase.prep, -110, 20),
      (Phase.preheat, -105, 15),
      (Phase.cook, -90, 75),
      (Phase.cook, -55, 55),
      (Phase.finish, -15, 15),
      (Phase.finish, 0, 0),
      (Phase.rested, 0, null),
      (Phase.serve, 0, null),
    ]);
  });

  test('a long rest can absorb the oven change and second cook', () {
    final roast = dish('roast', cook: 75, rest: 30);
    final rolls = dish('rolls', cook: 20, temp: 180);
    final plan = schedule([rolls, roast], kitchen);

    expect(plan.waits, isEmpty);
    expect(
      plan.steps
          .where((s) => s.oven != null)
          .map((s) => (s.phase, s.offset, s.temp)),
      [
        (Phase.preheat, -120, 200),
        (Phase.cook, -105, 200),
        (Phase.finish, -30, 200),
        (Phase.change, -30, 180),
        (Phase.cook, -20, 180),
        (Phase.finish, 0, 180),
      ],
    );
  });

  test('conflicts minimize waiting after rest in either input order', () {
    final long = dish('long', cook: 60, rest: 5);
    final quick = dish('quick', cook: 10, temp: 180);
    for (final dishes in [
      [long, quick],
      [quick, long],
    ]) {
      final plan = schedule(dishes, kitchen);
      expect(plan.waits, [(dish: long, minutes: 15)]);
      expect(
        plan.steps.singleWhere((s) => s.phase == Phase.rested).offset,
        -15,
      );
      expect(plan.minutes, 95);
    }
  });

  test('two dishes sharing a temperature can outweigh one shorter dish', () {
    final short = dish('short', cook: 20, temp: 180);
    final plan = schedule([short, dish('a'), dish('b')], kitchen);
    expect(plan.waits, [(dish: short, minutes: 40)]);
    expect(plan.steps.where((s) => s.phase == Phase.change), hasLength(1));
  });

  test('separate ovens remove conflicts and each gets a preheat step', () {
    final dishes = List.generate(
      12,
      (i) => dish('$i', temp: 180.0 + (i % 3) * 10),
    );
    final plan = schedule(dishes, kitchen.copyWith(ovens: 3));
    expect(plan.waits, isEmpty);
    expect(plan.minutes, 45);
    final heats = plan.steps.where((s) => s.phase == Phase.preheat);
    expect(heats, hasLength(3));
    for (final step in plan.steps.where((s) => s.phase == Phase.cook)) {
      expect(step.temp, heats.singleWhere((s) => s.oven == step.oven).temp);
    }
  });

  test('stovetop, air fryer and prep-only dishes require no oven', () {
    final salad = dish(
      'salad',
      method: Method.noCook,
      prep: 5,
      cook: 0,
      rest: 10,
    );
    final soup = dish('soup', method: Method.stovetop);
    final chips = dish('chips', method: Method.airFryer, cook: 20);
    final plan = schedule([salad, soup, chips], kitchen.copyWith(ovens: 0));

    expect(plan.error, isNull);
    expect(plan.minutes, 30);
    expect(plan.steps.every((s) => s.oven == null), isTrue);
    expect(
      plan.steps.where((s) => s.dish == salad).map((s) => (s.phase, s.offset)),
      [(Phase.prep, -15), (Phase.finish, -10), (Phase.rested, 0)],
    );
    expect(plan.steps.last.phase, Phase.serve);
  });

  test('instant changes keep handover actions in the right order', () {
    final plan = schedule([
      dish('a'),
      dish('b', temp: 190),
    ], kitchen.copyWith(preheat: 0, change: 0));
    expect(plan.steps.map((s) => s.phase), [
      Phase.cook,
      Phase.finish,
      Phase.change,
      Phase.cook,
      Phase.finish,
      Phase.serve,
    ]);
    expect(plan.steps.map((s) => s.id).toSet(), hasLength(plan.steps.length));
  });

  test('empty and impossible meals do not create timers', () {
    final empty = schedule([], kitchen);
    expect(empty.steps, isEmpty);
    expect(empty.minutes, 0);
    expect(empty.error, isNull);
    final invalid = schedule([dish('roast')], kitchen.copyWith(ovens: 0));
    expect(invalid.error, isNotEmpty);
    expect(invalid.steps, isEmpty);
  });

  test('temperatures that round to the same setting share one oven', () {
    final celsius = dish('a', temp: 190.6);
    final fahrenheit = dish('b', temp: (375 - 32) / 1.8);
    for (final unit in Unit.values) {
      final plan = schedule([
        celsius,
        fahrenheit,
      ], kitchen.copyWith(unit: unit));
      expect(plan.minutes, 45);
      expect(plan.waits, isEmpty);
      expect(plan.steps.where((s) => s.phase == Phase.change), isEmpty);
    }
  });

  test('random schedules keep ovens at the right temperature while in use', () {
    final random = Random(42);
    for (var n = 0; n < 100; n++) {
      final settings = Kitchen(
        ovens: 1 + random.nextInt(3),
        change: random.nextInt(20),
      );
      final dishes = List.generate(
        1 + random.nextInt(7),
        (i) => dish(
          '$i',
          temp: 160.0 + 10 * random.nextInt(5),
          cook: 1 + random.nextInt(90),
          rest: random.nextInt(30),
        ),
      );
      final plan = schedule(dishes, settings);
      final active = <int, Set<Dish>>{};
      final heat = <int, Step>{};
      for (final step in plan.steps) {
        final oven = step.oven;
        if (oven == null) continue;
        final inUse = active[oven] ??= {};
        switch (step.phase) {
          case Phase.preheat:
          case Phase.change:
            expect(inUse, isEmpty);
            heat[oven] = step;
          case Phase.cook:
            final setup = heat[oven]!;
            expect(setup.temp, step.temp);
            expect(
              setup.offset + setup.duration!,
              lessThanOrEqualTo(step.offset),
            );
            inUse.add(step.dish!);
          case Phase.finish:
            expect(inUse.remove(step.dish), isTrue);
            expect(step.offset + step.dish!.rest, lessThanOrEqualTo(0));
          default:
            fail('Unexpected oven step: ${step.phase}');
        }
      }
      expect(active.values, everyElement(isEmpty));
    }
  });

  test('meal and kitchen settings survive JSON storage', () {
    final saved = Meal(
      id: 'm',
      name: 'Dinner',
      serve: DateTime(2026, 11, 6, 18, 30),
      dishes: [
        dish('a'),
        dish('b').copyWith(method: Method.airFryer, temp: 190.5),
      ],
    );
    final meal = Meal.fromJson(
      jsonDecode(jsonEncode(saved)) as Map<String, dynamic>,
    );
    expect(meal.toJson(), saved.toJson());
    expect(meal.serve, saved.serve);
    final changed = meal.copyWith(name: 'Tomorrow');
    expect(meal.name, 'Dinner');
    expect(changed.name, 'Tomorrow');

    final settings = kitchen.copyWith(unit: Unit.f, ovens: 0, sound: false);
    final restored = Kitchen.fromJson(
      jsonDecode(jsonEncode(settings)) as Map<String, dynamic>,
    );
    expect(restored.toJson(), settings.toJson());
  });
}
