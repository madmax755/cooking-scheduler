import 'package:material_ui/material_ui.dart' hide Step;
import 'package:flutter/services.dart';
import 'alerts.dart';
import 'design.dart';
import 'format.dart';
import 'model.dart';

Future<String?> editName(BuildContext context, {String? current}) {
  final form = GlobalKey<FormState>();
  String name = current ?? '';
  return showSheet<String>(
    context,
    Builder(
      builder: (context) {
        void save() {
          if (form.currentState!.validate()) {
            Navigator.pop(context, name.trim());
          }
        }

        return Sheet(
          current == null ? 'New meal' : 'Rename meal',
          children: [
            Form(
              key: form,
              child: TextFormField(
                initialValue: name,
                autofocus: true,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Meal name',
                  hintText: 'Friday dinner',
                ),
                onChanged: (s) => name = s,
                validator: (s) => s!.trim().isEmpty ? 'Enter a name' : null,
                onFieldSubmitted: (_) => save(),
              ),
            ),
            gap,
            FilledButton(
              onPressed: save,
              child: Text(current == null ? 'Create meal' : 'Save changes'),
            ),
          ],
        );
      },
    ),
  );
}

Widget _number(
  String label,
  int initial,
  ValueChanged<int> save, {
  int min = 0,
  int max = 1440,
  String? suffix = 'min',
}) {
  return TextFormField(
    key: ValueKey(label),
    initialValue: initial.toString(),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(labelText: label, suffixText: suffix),
    validator: (raw) {
      final n = int.tryParse(raw ?? '');
      return n == null || n < min || n > max ? '$min–$max' : null;
    },
    onChanged: (v) => save(int.tryParse(v) ?? 0),
  );
}

Widget _choice<T>(
  String label,
  T value,
  List<T> options,
  String Function(T) display,
  ValueChanged<T> change,
) {
  return DropdownButtonFormField<T>(
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    initialValue: value,
    items: [
      for (final item in options)
        DropdownMenuItem(value: item, child: Text(display(item))),
    ],
    onChanged: (v) {
      if (v != null) change(v);
    },
  );
}

Future<Dish?> editDish(BuildContext context, Kitchen kitchen, {Dish? dish}) {
  final form = GlobalKey<FormState>();
  final unit = kitchen.unit;
  var name = dish?.name ?? '';
  var method =
      dish?.method ?? (kitchen.ovens > 0 ? Method.oven : Method.stovetop);
  var temp = unit.degrees((dish?.temp ?? 0) > 0 ? dish!.temp : 200);
  var prep = dish?.prep ?? 0;
  var cook = dish?.cook ?? 30;
  var rest = dish?.rest ?? 0;
  return showSheet<Dish>(
    context,
    StatefulBuilder(
      builder: (context, refresh) {
        final noCook = method == Method.noCook;
        void save() {
          if (!form.currentState!.validate()) return;
          final degrees = dish != null && unit.degrees(dish.temp) == temp
              ? dish.temp
              : unit == Unit.f
              ? (temp - 32) / 1.8
              : temp.toDouble();
          Navigator.pop(
            context,
            Dish(
              id: dish?.id ?? uid(),
              name: name.trim(),
              method: method,
              temp: method.hasHeat ? degrees : 0,
              prep: prep,
              cook: noCook ? 0 : cook,
              rest: rest,
            ),
          );
        }

        return Sheet(
          dish == null ? 'Add dish' : 'Edit dish',
          children: [
            Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    initialValue: name,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    maxLength: 55,
                    decoration: const InputDecoration(
                      labelText: 'Dish name',
                      hintText: 'Roast chicken',
                    ),
                    validator: (value) =>
                        value!.trim().isEmpty ? 'Enter a dish name' : null,
                    onChanged: (v) => name = v,
                  ),
                  gap,
                  _choice(
                    'Cooking method',
                    method,
                    Method.values,
                    methodName,
                    (v) => refresh(() {
                      method = v;
                      if (method == Method.noCook && prep == 0) prep = 10;
                      if (method != Method.noCook && cook == 0) cook = 30;
                    }),
                  ),
                  if (method.hasHeat) ...[
                    gap,
                    _number(
                      'Temperature',
                      temp,
                      (v) => temp = v,
                      min: unit.degrees(20),
                      max: unit.degrees(500),
                      suffix: '°${unit.label}',
                    ),
                  ],
                  if (method == Method.oven && kitchen.ovens == 0) ...[
                    gap,
                    const Text(
                      'Set the number of ovens in Settings to schedule this dish.',
                      style: TextStyle(color: red),
                    ),
                  ],
                  gap,
                  KeyedSubtree(
                    key: ValueKey(noCook),
                    child: _number(
                      'Prep time',
                      prep,
                      (v) => prep = v,
                      min: noCook ? 1 : 0,
                    ),
                  ),
                  if (!noCook) ...[
                    gap,
                    _number('Cook time', cook, (v) => cook = v, min: 1),
                  ],
                  gap,
                  _number('Rest time', rest, (v) => rest = v),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: save,
                    child: Text(dish == null ? 'Add dish' : 'Save changes'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

Future<Kitchen?> settings(
  BuildContext context,
  Kitchen kitchen,
  Alerts alerts,
) {
  final form = GlobalKey<FormState>();
  var k = kitchen;
  String? message;
  return showSheet<Kitchen>(
    context,
    StatefulBuilder(
      builder: (context, refresh) => Sheet(
        'Settings',
        children: [
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _choice(
                  'Ovens',
                  k.ovens,
                  [0, 1, 2, 3, 4],
                  (n) => n == 0
                      ? 'No ovens'
                      : n == 1
                      ? '1 oven'
                      : '$n ovens',
                  (n) => k = k.copyWith(ovens: n),
                ),
                gap,
                _choice(
                  'Temperature',
                  k.unit,
                  Unit.values,
                  (u) => u == Unit.c ? 'Celsius (°C)' : 'Fahrenheit (°F)',
                  (v) => k = k.copyWith(unit: v),
                ),
                gap,
                _number(
                  'Preheat time',
                  k.preheat,
                  (v) => k = k.copyWith(preheat: v),
                  max: 180,
                ),
                gap,
                _number(
                  'Temperature change',
                  k.change,
                  (v) => k = k.copyWith(change: v),
                  max: 180,
                ),
                gap,
                const Text(
                  'Dishes at the same temperature share an oven. Check that they fit. Prep and other appliances can overlap.',
                  style: caption,
                ),
                gap,
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sound alerts', style: labelStyle),
                  value: k.sound,
                  onChanged: (v) => refresh(() => k = k.copyWith(sound: v)),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final error = await alerts.testSound();
                    if (context.mounted) {
                      refresh(
                        () => message = error ?? 'Test notification sent.',
                      );
                    }
                  },
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Test notification'),
                ),
                if (message != null) ...[gap, Text(message!, style: caption)],
                gap,
                FilledButton(
                  onPressed: () {
                    if (form.currentState!.validate()) {
                      Navigator.pop(context, k);
                    }
                  },
                  child: const Text('Save settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

typedef ServingChoice = ({DateTime serve, bool startNow});
Future<ServingChoice?> servingTime(BuildContext context, Meal meal, Plan plan) {
  final now = DateTime.now();
  var value = meal.serve.isAfter(now) ? meal.serve : nextDinner();
  final length = Duration(minutes: plan.minutes);
  return showSheet<ServingChoice>(
    context,
    StatefulBuilder(
      builder: (context, refresh) {
        final start = value.subtract(length);
        final local = MaterialLocalizations.of(context);
        return Sheet(
          'Serving time',
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today_outlined, size: 19),
              label: Text(local.formatMediumDate(value)),
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: value,
                  firstDate: now,
                  lastDate: DateTime(now.year + 10, 12, 31),
                );
                if (date != null && context.mounted) {
                  refresh(
                    () => value = DateTime(
                      date.year,
                      date.month,
                      date.day,
                      value.hour,
                      value.minute,
                    ),
                  );
                }
              },
            ),
            gap,
            OutlinedButton.icon(
              icon: const Icon(Icons.access_time),
              label: Text('Serve at ${time(value)}'),
              onPressed: () async {
                final selection = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(value),
                );
                if (selection != null && context.mounted) {
                  refresh(
                    () => value = DateTime(
                      value.year,
                      value.month,
                      value.day,
                      selection.hour,
                      selection.minute,
                    ),
                  );
                }
              },
            ),
            gap,
            if (plan.minutes > 0)
              Text(
                start.isBefore(DateTime.now())
                    ? 'The first step would be in the past. Choose a later time or start now.'
                    : 'Start cooking ${day(start).toLowerCase()} at ${time(start)}.',
                style: caption,
              ),
            gap,
            if (plan.minutes > 0) ...[
              TextButton(
                onPressed: () => Navigator.pop(context, (
                  serve: DateTime.now().add(length),
                  startNow: true,
                )),
                child: Text(
                  'Start now · Serve at ${time(DateTime.now().add(length))}',
                ),
              ),
              gap,
            ],
            FilledButton(
              onPressed: value.isAfter(DateTime.now())
                  ? () =>
                        Navigator.pop(context, (serve: value, startNow: false))
                  : null,
              child: const Text('Update time'),
            ),
          ],
        );
      },
    ),
  );
}
