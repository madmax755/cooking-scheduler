import 'package:material_ui/material_ui.dart' hide Step;

import 'format.dart';
import 'model.dart';

const _ink = Color(0xff26392f);
const _muted = Color(0xff696e64);
const _line = Color(0xffe6e2d8);
const _marker = Color(0xffc84429);
const _caption = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  color: _muted,
);
const _divider = Divider(height: 1, thickness: 1, color: _line);

const _labels = {
  Phase.preheat: 'Preheat',
  Phase.change: 'Adjust heat',
  Phase.prep: 'Prep',
  Phase.cook: 'Cook',
  Phase.finish: 'Rest',
};
const _colors = {
  Phase.preheat: Color(0xffed9d80),
  Phase.change: Color(0xffed9d80),
  Phase.prep: Color(0xfff6ce8f),
  Phase.cook: Color(0xffa9c9ad),
  Phase.finish: Color(0xffc5c7ed),
};

class CookingChart extends StatefulWidget {
  const CookingChart({
    super.key,
    required this.plan,
    required this.meal,
    required this.kitchen,
    this.now,
  });

  final Plan plan;
  final Meal meal;
  final Kitchen kitchen;
  final DateTime? now;

  @override
  State<CookingChart> createState() => _CookingChartState();
}

class _CookingChartState extends State<CookingChart> {
  final _expanded = <String>{};

  int get _minutes => widget.plan.minutes;
  DateTime _at(int offset) => widget.meal.serve.add(Duration(minutes: offset));

  String _stamp(DateTime instant) {
    if (DateUtils.isSameDay(_at(-_minutes), widget.meal.serve)) {
      return time(instant);
    }
    return '${MaterialLocalizations.of(context).formatShortMonthDay(instant)}\n${time(instant)}';
  }

  @override
  Widget build(BuildContext context) {
    if (_minutes <= 0) return const SizedBox.shrink();
    final lanes = <String, List<Step>>{};
    final phases = <Phase>{};
    // The scheduler emits steps in time order. Each oven gets one lane
    // containing all its heating intervals, including temperature changes.
    for (final step in widget.plan.steps) {
      if ((step.duration ?? 0) <= 0 || !_labels.containsKey(step.phase)) {
        continue;
      }
      phases.add(step.phase);
      final key = step.dish == null
          ? 'oven-${step.oven}'
          : 'dish-${step.dish!.id}';
      (lanes[key] ??= []).add(step);
    }

    final now = widget.now;
    final active =
        now != null &&
        !now.isBefore(_at(-_minutes)) &&
        !now.isAfter(widget.meal.serve);
    final progress = active
        ? now.difference(_at(-_minutes)).inMilliseconds / (_minutes * 60000)
        : null;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Wrap(
                spacing: 16,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (phases.contains(Phase.change))
                    _key(Phase.change, 'Oven heat')
                  else if (phases.contains(Phase.preheat))
                    _key(Phase.preheat, 'Preheat'),
                  for (final phase in [Phase.prep, Phase.cook, Phase.finish])
                    if (phases.contains(phase)) _key(phase, _labels[phase]!),
                  if (active)
                    Text(
                      'Now ${time(now)}',
                      style: _caption.copyWith(color: _marker),
                    ),
                ],
              ),
            ),
            _divider,
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 10),
              child: _axis(),
            ),
            for (final lane in lanes.entries) ...[
              _divider,
              _lane(lane.key, lane.value, progress),
            ],
          ],
        ),
      ),
    );
  }

  Widget _key(Phase phase, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _swatch(phase),
      const SizedBox(width: 6),
      Text(label, style: _caption.copyWith(color: _ink)),
    ],
  );

  Widget _swatch(Phase phase) => Container(
    height: 11,
    width: 11,
    decoration: BoxDecoration(
      color: _colors[phase],
      borderRadius: BorderRadius.circular(3),
    ),
  );

  Widget _axis() => LayoutBuilder(
    builder: (context, constraints) {
      final room =
          constraints.maxWidth / MediaQuery.textScalerOf(context).scale(12);
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(_stamp(_at(-_minutes)), style: _caption)),
          if (_minutes > 1 && room > 20)
            Flexible(
              child: Text(
                _stamp(_at(-(_minutes / 2).round())),
                style: _caption,
                textAlign: TextAlign.center,
              ),
            ),
          Flexible(
            child: Text(
              _stamp(widget.meal.serve),
              style: _caption,
              textAlign: TextAlign.right,
            ),
          ),
        ],
      );
    },
  );

  Widget _lane(String key, List<Step> steps, double? progress) {
    final first = steps.first;
    final last = steps.last;
    final title = first.dish?.name ?? 'Oven ${first.oven}';
    final range =
        '${time(_at(first.offset))} – ${time(_at(last.offset + last.duration!))}';
    final open = _expanded.contains(key);
    return Column(
      children: [
        Semantics(
          expanded: open,
          button: true,
          child: InkWell(
            onTap: () => setState(() {
              if (!_expanded.remove(key)) _expanded.add(key);
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OverflowBar(
                          alignment: MainAxisAlignment.spaceBetween,
                          spacing: 8,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _ink,
                              ),
                            ),
                            Text(range, style: _caption),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                      AnimatedRotation(
                        turns: open ? .5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: const Icon(
                          Icons.keyboard_arrow_down,
                          color: _muted,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _track(steps, progress),
                ],
              ),
            ),
          ),
        ),
        if (open)
          for (final step in steps) _detail(step),
      ],
    );
  }

  Widget _track(List<Step> steps, double? progress) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scale = width / _minutes;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            height: 26,
            width: width,
            decoration: BoxDecoration(
              color: const Color(0xfff5f4ef),
              borderRadius: BorderRadius.circular(7),
            ),
          ),
          for (final step in steps)
            Positioned(
              left: (_minutes + step.offset) * scale,
              width: step.duration! * scale,
              height: 26,
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _colors[step.phase],
                  borderRadius: BorderRadius.circular(6),
                ),
                child: step.duration! * scale >= 46
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${step.duration}m',
                          style: _caption.copyWith(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          if (progress != null)
            Positioned(
              left: width * progress - 1,
              top: -3,
              bottom: -3,
              width: 2,
              child: const ColoredBox(color: _marker),
            ),
        ],
      );
    },
  );

  Widget _detail(Step step) {
    final text = [
      _labels[step.phase]!,
      if (step.phase == Phase.cook)
        step.oven == null ? step.dish!.method.label : 'Oven ${step.oven}',
      if (step.phase != Phase.finish && step.temp != null)
        temperature(step.temp!, widget.kitchen.unit),
      duration(step.duration!),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          _swatch(step.phase),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: _caption.copyWith(color: _ink)),
          ),
          const SizedBox(width: 8),
          Text(
            _stamp(_at(step.offset)),
            style: _caption,
            textAlign: TextAlign.right,
          ),
        ],
      ),
    );
  }
}
