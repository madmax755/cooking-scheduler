import 'package:material_ui/material_ui.dart' hide Step;
import 'chart.dart';
import 'design.dart';
import 'format.dart';
import 'model.dart';

class DishArt extends StatelessWidget {
  const DishArt(this.dish, {super.key, required this.size});
  final Dish dish;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = dish.name.toLowerCase();
    final corner = switch (name) {
      _ when RegExp('chicken|turkey|duck').hasMatch(name) => Alignment.topLeft,
      _ when name.contains('potato') => Alignment.topRight,
      _ when name.contains('carrot') => Alignment.bottomLeft,
      _ when name.contains('green bean') => Alignment.bottomRight,
      _ => null,
    };
    return SizedBox.square(
      dimension: size,
      child: corner == null
          ? CircleAvatar(
              backgroundColor: pale,
              foregroundColor: green,
              child: Icon(methodIcon(dish.method), size: size * .48),
            )
          : ClipRect(
              child: OverflowBox(
                alignment: corner,
                maxHeight: size * 2,
                minHeight: size * 2,
                minWidth: size * 2,
                maxWidth: size * 2,
                child: Image.asset(
                  'assets/dishes.png',
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
    );
  }
}

enum DishAction { edit, duplicate, remove }

class DishCard extends StatelessWidget {
  const DishCard({
    super.key,
    required this.dish,
    required this.kitchen,
    required this.onAction,
    this.now,
    this.current,
    this.meal,
  });
  final Dish dish;
  final Kitchen kitchen;
  final ValueChanged<DishAction> onAction;
  final DateTime? now;
  final Step? current;
  final Meal? meal;

  Widget _detail(IconData icon, String label) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: muted),
      const SizedBox(width: 6),
      Expanded(child: Text(label, style: caption)),
    ],
  );
  String _status() {
    final step = current!;
    final remaining = at(
      meal!,
      step,
    ).add(Duration(minutes: step.duration ?? 0)).difference(now!);
    if (remaining <= Duration.zero) return 'Ready';
    final activity = switch (step.phase) {
      Phase.cook => 'Cooking',
      Phase.prep => 'Prep',
      _ => 'Resting',
    };
    return '$activity · ${countdown(remaining)}';
  }

  @override
  Widget build(BuildContext context) {
    final active = now != null;
    final details = [
      if (dish.prep > 0) '${duration(dish.prep)} prep',
      if (dish.cook > 0) '${duration(dish.cook)} cook',
      if (dish.rest > 0) '${duration(dish.rest)} rest',
    ].join(' · ');
    final method =
        dish.method.label +
        (dish.method.hasHeat
            ? ' · ${temperature(dish.temp, kitchen.unit)}'
            : '');
    return Panel(
      child: InkWell(
        onTap: active ? null : () => onAction(DishAction.edit),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 375;
            return Stack(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 12 : 16,
                    14,
                    active ? 14 : 36,
                    14,
                  ),
                  child: Row(
                    children: [
                      DishArt(
                        dish,
                        size: box.maxWidth < 306
                            ? 55
                            : compact
                            ? 70
                            : 83,
                      ),
                      SizedBox(width: compact ? 12 : 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dish.name,
                              style: labelStyle.copyWith(
                                fontSize: compact ? 17 : 19,
                                letterSpacing: -.45,
                              ),
                            ),
                            const SizedBox(height: 6),
                            _detail(methodIcon(dish.method), method),
                            const SizedBox(height: 4),
                            _detail(Icons.schedule, details),
                            if (current != null) ...[
                              const SizedBox(height: 8),
                              Text(_status(), style: labelStyle),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (!active)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: PopupMenuButton<DishAction>(
                      tooltip: 'Options for ${dish.name}',
                      icon: const Icon(Icons.more_horiz, color: muted),
                      onSelected: onAction,
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: DishAction.edit,
                          child: Text('Edit dish'),
                        ),
                        PopupMenuItem(
                          value: DishAction.duplicate,
                          child: Text('Duplicate'),
                        ),
                        PopupMenuItem(
                          value: DishAction.remove,
                          child: Text('Remove', style: TextStyle(color: red)),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.meal,
    required this.plan,
    required this.kitchen,
    this.now,
    required this.onAdd,
    required this.onSettings,
  });
  final Meal meal;
  final Plan plan;
  final Kitchen kitchen;
  final DateTime? now;
  final VoidCallback onAdd, onSettings;
  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  bool chart = false;
  Widget mode(bool value) => IconButton(
    tooltip: value ? 'Chart view' : 'List view',
    onPressed: () => setState(() => chart = value),
    style: IconButton.styleFrom(
      backgroundColor: chart == value ? green : Colors.transparent,
      foregroundColor: chart == value ? Colors.white : muted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    ),
    icon: Icon(
      value ? Icons.view_timeline_outlined : Icons.format_list_bulleted,
      size: 20,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final meal = widget.meal;
    final now = widget.now;
    final crossDay = !DateUtils.isSameDay(
      meal.serve,
      meal.serve.subtract(Duration(minutes: plan.minutes)),
    );
    final steps = plan.steps
        .where((s) => s.phase != Phase.rested || s.offset != 0)
        .toList();
    final next = now == null
        ? -1
        : steps.indexWhere((s) => at(meal, s).isAfter(now));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Cooking timeline',
                style: heading(
                  MediaQuery.sizeOf(context).width > 750 ? 27 : 23,
                ),
              ),
            ),
            if (steps.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xffefefe7),
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [mode(false), mode(true)]),
              ),
          ],
        ),
        gap,
        for (final wait in plan.waits) ...[
          Panel(
            color: const Color(0xffffedcf),
            padding: const EdgeInsets.all(13),
            child: Text(
              '${wait.dish.name} will be ready ${duration(wait.minutes)} early to free up the oven.',
            ),
          ),
          gap,
        ],
        if (steps.isEmpty)
          Panel(
            padding: const EdgeInsets.all(25),
            child: Column(
              children: [
                const Icon(Icons.restaurant_menu, size: 36),
                gap,
                Text(
                  plan.error ?? 'Add a dish to build your cooking timeline.',
                  textAlign: TextAlign.center,
                ),
                gap,
                OutlinedButton(
                  onPressed: plan.error != null
                      ? widget.onSettings
                      : widget.onAdd,
                  child: Text(plan.error != null ? 'Settings' : 'Add dish'),
                ),
              ],
            ),
          )
        else if (chart)
          CookingChart(
            plan: plan,
            meal: meal,
            kitchen: widget.kitchen,
            now: now,
          )
        else
          Panel(
            child: Column(
              children: [
                for (final (i, s) in steps.indexed)
                  _TimelineRow(
                    step: s,
                    kitchen: widget.kitchen,
                    timestamp: at(meal, s),
                    showDate: crossDay,
                    first: i == 0,
                    upcoming: next == i,
                    past: now != null && !at(meal, s).isAfter(now),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.step,
    required this.timestamp,
    required this.kitchen,
    required this.past,
    required this.first,
    required this.upcoming,
    required this.showDate,
  });
  final Step step;
  final DateTime timestamp;
  final Kitchen kitchen;
  final bool past, first, upcoming, showDate;
  @override
  Widget build(BuildContext context) {
    final serve = step.phase == Phase.serve;
    final (icon, bg, fg) = switch (step.phase) {
      Phase.serve => (Icons.restaurant, green, Colors.white),
      Phase.preheat || Phase.change => (
        Icons.local_fire_department_outlined,
        const Color(0xfffce6dc),
        red,
      ),
      Phase.prep => (
        Icons.restaurant_menu,
        const Color(0xfffaedcb),
        const Color(0xff995e15),
      ),
      Phase.cook when step.dish!.method == Method.oven => (
        Icons.microwave_outlined,
        const Color(0xfffaedcb),
        const Color(0xff995e15),
      ),
      Phase.cook => (methodIcon(step.dish!.method), pale, green),
      Phase.finish when (step.duration ?? 0) > 0 => (
        Icons.eco_outlined,
        const Color(0xffeee8f5),
        const Color(0xff805e99),
      ),
      Phase.finish => (
        Icons.file_upload_outlined,
        const Color(0xfffce6dc),
        red,
      ),
      Phase.rested => (Icons.done, pale, green),
    };
    final text = instruction(step, kitchen);
    final name =
        step.dish?.name ??
        (serve ? text : temperature(step.temp!, kitchen.unit));
    final index = text.indexOf(name);
    return LayoutBuilder(
      builder: (context, box) {
        final small = box.maxWidth < 520;
        final inset = small ? 10.0 : 20.0;
        final spacing = small ? 9.0 : 15.0;
        final label = small ? 65.0 : 80.0;
        final note = (step.duration ?? 0) > 0 ? duration(step.duration!) : '';
        final stamp = Text(
          [if (showDate) day(timestamp), time(timestamp)].join('\n'),
          style: labelStyle.copyWith(fontSize: small ? 12 : 14),
        );
        return ColoredBox(
          color: serve
              ? pale
              : upcoming
              ? const Color(0xffffefda)
              : cream,
          child: Opacity(
            opacity: past && !serve ? 0.6 : 1,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (!serve)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: inset + label + spacing + 17,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: first ? 0.5 : 1,
                        child: Container(width: 1, color: line),
                      ),
                    ),
                  ),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: small ? 70 : 64),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: inset,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        SizedBox(width: label, child: stamp),
                        SizedBox(width: spacing),
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: bg,
                          child: Icon(
                            past ? Icons.check : icon,
                            size: 19,
                            color: fg,
                          ),
                        ),
                        SizedBox(width: spacing),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: index < 0
                                      ? [TextSpan(text: text)]
                                      : [
                                          TextSpan(
                                            text: text.substring(0, index),
                                          ),
                                          TextSpan(
                                            text: name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          TextSpan(
                                            text: text.substring(
                                              index + name.length,
                                            ),
                                          ),
                                        ],
                                ),
                                style: TextStyle(
                                  fontSize: serve
                                      ? 17
                                      : small
                                      ? 14
                                      : 16,
                                  color: ink,
                                  height: 1.32,
                                ),
                              ),
                              if (small && note.isNotEmpty)
                                Text(note, style: caption),
                            ],
                          ),
                        ),
                        if (!small && note.isNotEmpty) ...[
                          SizedBox(width: spacing),
                          Text(note, style: caption),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
