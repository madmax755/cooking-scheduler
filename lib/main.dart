import 'dart:async';
import 'package:material_ui/material_ui.dart' hide Step;
import 'alerts.dart';
import 'book.dart';
import 'design.dart';
import 'editors.dart';
import 'format.dart';
import 'model.dart';
import 'planner.dart';
import 'schedule.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = Storage();
  final alerts = Alerts();
  await alerts.init();
  final book = await storage.load();
  runApp(Simmer(initial: book, alerts: alerts, save: storage.write));
}

class Simmer extends StatelessWidget {
  const Simmer({
    super.key,
    required this.initial,
    required this.alerts,
    required this.save,
  });
  final Book initial;
  final Alerts alerts;
  final Future<void> Function(Book) save;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Simmer',
    theme: simmerTheme(),
    debugShowCheckedModeBanner: false,
    home: Home(initial: initial, alerts: alerts, save: save),
  );
}

class Home extends StatefulWidget {
  const Home({
    super.key,
    required this.initial,
    required this.alerts,
    required this.save,
  });
  final Book initial;
  final Alerts alerts;
  final Future<void> Function(Book) save;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late Book book = widget.initial;
  Meal get meal => book.meal;
  Kitchen get kitchen => book.kitchen;
  bool get running => book.running;
  late Plan plan = schedule(meal.dishes, kitchen);
  DateTime get start => meal.serve.subtract(Duration(minutes: plan.minutes));
  DateTime now = DateTime.now();
  final scroll = ScrollController();
  late final Timer ticker;
  late bool timeline = running;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void tick() {
    final current = DateTime.now();
    if (running || !DateUtils.isSameDay(now, current)) {
      setState(() => now = current);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) tick();
  }

  @override
  void dispose() {
    ticker.cancel();
    scroll.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void message(String text, {VoidCallback? undo}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: undo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  void update(Book next) {
    setState(() {
      book = next;
      plan = schedule(meal.dishes, kitchen);
    });
    widget
        .save(book)
        .catchError(
          (Object _) => message('Could not save this change on your device.'),
        );
  }

  void change(Meal m) => update(book.select(m));

  Future<void> meals() async {
    final result = await showSheet<String>(
      context,
      StatefulBuilder(
        builder: (context, refresh) => Sheet(
          'My meals',
          children: [
            const Text(
              'Meals are saved automatically on this device.',
              style: caption,
            ),
            gap,
            for (final m in book.meals)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(m.name, style: labelStyle),
                subtitle: Text(
                  '${m.dishes.length} ${m.dishes.length == 1 ? 'dish' : 'dishes'} · ${day(m.serve)} at ${time(m.serve)}',
                ),
                onTap: () => Navigator.pop(context, m.id),
                trailing: m.id == meal.id
                    ? const Icon(Icons.check)
                    : IconButton(
                        tooltip: 'Delete ${m.name}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirm(
                                context,
                                'Delete meal?',
                                m.name,
                                'Delete',
                              ) &&
                              context.mounted) {
                            update(
                              book.copyWith(
                                meals: book.meals
                                    .where((v) => v.id != m.id)
                                    .toList(),
                              ),
                            );
                            refresh(() {});
                          }
                        },
                      ),
              ),
            gap,
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, 'new'),
              icon: const Icon(Icons.add),
              label: const Text('New meal'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (result == 'new') {
      final name = await editName(context);
      if (name == null || !mounted) return;
      change(Meal(id: uid(), name: name, serve: nextDinner(), dishes: []));
    } else {
      change(book.meals.firstWhere((m) => m.id == result));
    }
    timeline = false;
  }

  Future<void> rename() async {
    final name = await editName(context, current: meal.name);
    if (name != null && mounted) change(meal.copyWith(name: name));
  }

  Future<void> setup() async {
    final k = await settings(context, kitchen, widget.alerts);
    if (k != null && mounted) update(book.copyWith(kitchen: k));
  }

  Future<void> dishAction([
    DishAction action = DishAction.edit,
    Dish? dish,
  ]) async {
    final dishes = [...meal.dishes];
    switch (action) {
      case DishAction.edit:
        final d = await editDish(context, kitchen, dish: dish);
        if (d == null || !mounted) return;
        if (dish == null) {
          dishes.add(d);
        } else {
          dishes[dishes.indexOf(dish)] = d;
        }
      case DishAction.duplicate:
        dishes.add(dish!.copyWith(id: uid(), name: '${dish.name} (copy)'));
      case DishAction.remove:
        final index = dishes.indexOf(dish!);
        final id = meal.id;
        dishes.removeAt(index);
        message(
          'Dish removed',
          undo: () {
            if (id != meal.id || running || busy) return;
            final list = [...meal.dishes]
              ..insert(index.clamp(0, meal.dishes.length), dish);
            change(meal.copyWith(dishes: list));
          },
        );
    }
    change(meal.copyWith(dishes: dishes));
  }

  Future<void> chooseTime() async {
    final choice = await servingTime(context, meal, plan);
    if (choice == null || !mounted) return;
    if (choice.startNow) {
      await begin(immediate: true);
    } else {
      change(meal.copyWith(serve: choice.serve));
    }
  }

  Future<void> begin({bool immediate = false}) async {
    if (busy || running || plan.steps.isEmpty) return;
    if (!immediate && start.isBefore(DateTime.now())) {
      await chooseTime();
      return;
    }
    final deadline = immediate
        ? DateTime.now().add(Duration(minutes: plan.minutes))
        : meal.serve;
    // Persistence and OS timers share a millisecond clock.
    final target = meal.copyWith(
      serve: DateTime.fromMillisecondsSinceEpoch(
        deadline.millisecondsSinceEpoch,
      ),
    );
    setState(() => busy = true);
    final result = await widget.alerts.start([
      for (final step in plan.steps)
        (at: at(target, step), text: instruction(step, kitchen)),
    ], sound: kitchen.sound);
    if (!mounted) return;
    setState(() => busy = false);
    if (result != null) {
      message(result);
      return;
    }
    now = DateTime.now();
    timeline = true;
    update(book.select(target).copyWith(running: true, dismissed: 0));
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> stop() async {
    if (busy || !running) return;
    if (meal.serve.isAfter(DateTime.now()) &&
        !await confirm(
          context,
          'Stop timers?',
          'This will cancel all remaining alerts for this meal.',
          'Stop timers',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      await widget.alerts.stop();
      if (!mounted) return;
      timeline = false;
      update(book.copyWith(running: false, dismissed: 0));
    } catch (_) {
      message('Could not cancel device timers. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _bar(bool wide) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1190),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 24 : 14,
            vertical: wide ? 11 : 6,
          ),
          child: Row(
            children: [
              Transform.rotate(
                angle: -.12,
                child: Image.asset('assets/timer.png', width: wide ? 42 : 35),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Simmer',
                  style: heading(
                    wide ? 35 : 29,
                  ).copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (wide)
                TextButton.icon(
                  onPressed: running ? null : meals,
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('My meals'),
                )
              else
                IconButton(
                  tooltip: 'My meals',
                  icon: const Icon(Icons.menu_book_outlined),
                  onPressed: running ? null : meals,
                ),
              const SizedBox(
                height: 19,
                child: VerticalDivider(color: line, width: 16),
              ),
              if (wide)
                TextButton.icon(
                  onPressed: running ? null : setup,
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('Settings'),
                )
              else
                IconButton(
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: running ? null : setup,
                ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _info(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: muted),
      const SizedBox(width: 5),
      Flexible(child: Text(label, style: caption)),
    ],
  );
  Widget _summary(bool wide) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(child: Text(meal.name, style: heading(wide ? 53 : 39))),
          if (!running)
            IconButton(
              tooltip: 'Rename meal',
              onPressed: rename,
              icon: const Icon(Icons.edit_outlined, size: 19, color: muted),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 13,
        runSpacing: 5,
        children: [
          InkWell(
            onTap: running ? null : chooseTime,
            child: _info(Icons.calendar_today_outlined, day(meal.serve)),
          ),
          if (plan.minutes > 0) ...[
            _info(Icons.schedule, '${duration(plan.minutes)} total'),
            _info(
              Icons.alarm,
              'Start at ${DateUtils.isSameDay(start, meal.serve) ? '' : '${day(start)} '}${time(start)}',
            ),
          ],
        ],
      ),
    ],
  );
  Widget _actions() => LayoutBuilder(
    builder: (context, box) {
      final small = box.maxWidth < 365;
      final tiny =
          box.maxWidth < 310 || MediaQuery.textScalerOf(context).scale(14) > 17;
      final serve = OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 7),
        ),
        onPressed: running ? null : chooseTime,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            if (!small) const Icon(Icons.schedule, size: 18),
            const Text(
              'Serve at',
              style: TextStyle(fontWeight: FontWeight.w500, color: muted),
            ),
            Text(time(meal.serve), style: labelStyle),
            if (!running) const Icon(Icons.expand_more, size: 16),
          ],
        ),
      );
      final timers = FilledButton.icon(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        onPressed: running
            ? stop
            : plan.steps.isEmpty
            ? null
            : begin,
        icon: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(
                running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                size: 20,
              ),
        label: Text(
          running
              ? (meal.serve.isAfter(now) ? 'Stop timers' : 'End meal')
              : 'Start timers',
        ),
      );
      if (tiny) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [serve, const SizedBox(height: 8), timers],
        );
      }
      return Row(
        children: [
          Expanded(flex: 55, child: serve),
          const SizedBox(width: 10),
          Expanded(flex: 45, child: timers),
        ],
      );
    },
  );
  Widget _dishes() {
    final active = <String, Step>{};
    if (running) {
      for (final s in plan.steps) {
        if (s.dish != null && !at(meal, s).isAfter(now)) active[s.dish!.id] = s;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 9,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Dishes', style: heading(26)),
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: pale,
                    child: Text(
                      '${meal.dishes.length}',
                      style: labelStyle.copyWith(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            if (!running)
              OutlinedButton.icon(
                onPressed: dishAction,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add dish'),
              ),
          ],
        ),
        gap,
        if (meal.dishes.isEmpty) ...[
          Panel(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  const Icon(Icons.restaurant_menu, size: 38),
                  gap,
                  Text('What’s cooking?', style: heading(23)),
                  gap,
                  const Text(
                    'Add your first dish to start planning.',
                    style: caption,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          gap,
        ],
        for (final dish in meal.dishes) ...[
          DishCard(
            key: ValueKey(dish.id),
            dish: dish,
            kitchen: kitchen,
            meal: meal,
            now: running ? now : null,
            current: active[dish.id],
            onAction: (a) => dishAction(a, dish),
          ),
          const SizedBox(height: 12),
        ],
        Material(
          color: pale,
          borderRadius: BorderRadius.circular(12),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: running ? null : setup,
            leading: const Icon(
              Icons.microwave_outlined,
              color: green,
              size: 20,
            ),
            trailing: running
                ? null
                : const Icon(Icons.tune, color: green, size: 19),
            title: Text(
              kitchen.ovens == 0
                  ? 'No ovens'
                  : '${kitchen.ovens} ${kitchen.ovens == 1 ? 'oven' : 'ovens'}  ·  ${duration(kitchen.preheat)} preheat',
              style: caption.copyWith(
                color: green,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _live() {
    final next = plan.steps.where((s) => at(meal, s).isAfter(now)).firstOrNull;
    final due = plan.steps
        .where(
          (s) =>
              at(meal, s).millisecondsSinceEpoch > book.dismissed &&
              !at(meal, s).isAfter(now),
        )
        .toList();
    return Material(
      color: green,
      borderRadius: BorderRadius.circular(15),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    next == null
                        ? 'Ready to serve!'
                        : 'Up next · ${instruction(next, kitchen)}',
                    style: labelStyle.copyWith(color: Colors.white),
                  ),
                ),
                if (next != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    countdown(at(meal, next).difference(now)),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
            if (due.isNotEmpty) ...[
              const Divider(color: Colors.white38, height: 24),
              for (final step in due)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${time(at(meal, step))}   ${instruction(step, kitchen)}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              gap,
              FilledButton(
                onPressed: () => update(
                  book.copyWith(
                    dismissed: at(meal, due.last).millisecondsSinceEpoch,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: cream,
                  foregroundColor: green,
                ),
                child: const Text('Got it'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width >= 860 &&
        MediaQuery.textScalerOf(context).scale(14) < 19;
    final steps = Timeline(
      meal: meal,
      plan: plan,
      kitchen: kitchen,
      now: running ? now : null,
      onAdd: dishAction,
      onSettings: setup,
    );
    return Scaffold(
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            children: [
              _bar(wide),
              Expanded(
                child: SingleChildScrollView(
                  controller: scroll,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1190),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          wide ? 24 : 16,
                          wide ? 30 : 21,
                          wide ? 24 : 16,
                          40,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (wide)
                              Row(
                                children: [
                                  Expanded(child: _summary(wide)),
                                  const SizedBox(width: 20),
                                  SizedBox(width: 390, child: _actions()),
                                ],
                              )
                            else ...[
                              _summary(false),
                              const SizedBox(height: 19),
                              _actions(),
                            ],
                            if (running) ...[gap, _live()],
                            if (wide) ...[
                              const Divider(height: 52, color: line),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 39, child: _dishes()),
                                  const SizedBox(width: 32),
                                  Expanded(flex: 61, child: steps),
                                ],
                              ),
                            ] else ...[
                              const SizedBox(height: 20),
                              SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(
                                    value: false,
                                    label: Text('Dishes'),
                                    icon: Icon(
                                      Icons.dinner_dining_outlined,
                                      size: 18,
                                    ),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    label: Text('Timeline'),
                                    icon: Icon(
                                      Icons.view_timeline_outlined,
                                      size: 18,
                                    ),
                                  ),
                                ],
                                selected: {timeline},
                                showSelectedIcon: false,
                                onSelectionChanged: (set) =>
                                    setState(() => timeline = set.first),
                                style: SegmentedButton.styleFrom(
                                  selectedBackgroundColor: green,
                                  selectedForegroundColor: Colors.white,
                                  side: const BorderSide(color: line),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),
                              if (timeline) steps else _dishes(),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
