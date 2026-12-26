import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;
import 'package:simmer/alerts.dart';
import 'package:simmer/book.dart';
import 'package:simmer/format.dart' as format;
import 'package:simmer/main.dart';
import 'package:simmer/model.dart';
import 'package:simmer/planner.dart';
import 'package:simmer/schedule.dart';

const _kitchen = Kitchen(ovens: 1);
const _dishes = [
  Dish(
    id: 'chicken',
    name: 'Lemon roast chicken',
    method: Method.oven,
    temp: 200,
    prep: 10,
    cook: 80,
    rest: 20,
  ),
  Dish(
    id: 'potatoes',
    name: 'Roast potatoes',
    method: Method.oven,
    temp: 200,
    prep: 20,
    cook: 60,
    rest: 0,
  ),
  Dish(
    id: 'carrots',
    name: 'Honey-glazed carrots',
    method: Method.oven,
    temp: 200,
    prep: 10,
    cook: 30,
    rest: 0,
  ),
  Dish(
    id: 'yorkshires',
    name: 'Yorkshire puddings',
    method: Method.oven,
    temp: 200,
    prep: 10,
    cook: 25,
    rest: 0,
  ),
  Dish(
    id: 'gravy',
    name: 'Pan gravy',
    method: Method.stovetop,
    temp: 0,
    prep: 5,
    cook: 10,
    rest: 0,
  ),
];

Dish _side(
  String name,
  Method method, {
  required int prep,
  required int cook,
  double temp = 0,
  int rest = 0,
}) => Dish(
  id: name.toLowerCase().replaceAll(' ', '-'),
  name: name,
  method: method,
  temp: temp,
  prep: prep,
  cook: cook,
  rest: rest,
);

Book _menu({required bool running, required DateTime now}) {
  final roast = Meal(
    id: 'sunday-roast',
    name: 'Sunday Roast',
    serve: DateTime(2026, 11, 22, 18),
    dishes: _dishes,
  );
  final plan = schedule(roast.dishes, _kitchen);
  final steps = plan.steps;
  expect(plan.error, isNull);
  expect(plan.waits, isEmpty);
  expect(steps.where((step) => step.phase == Phase.preheat), hasLength(1));
  expect(
    steps.where((step) => step.phase == Phase.cook && step.oven == 1),
    hasLength(4),
  );
  expect(
    steps
        .map((step) => format.instruction(step, _kitchen))
        .where((instruction) => RegExp(r'\bthe oven \d').hasMatch(instruction)),
    isEmpty,
  );
  final dismissed = running
      ? format
            .at(
              roast,
              steps.lastWhere((step) {
                return !format.at(roast, step).isAfter(now);
              }),
            )
            .millisecondsSinceEpoch
      : 0;
  return Book(
    kitchen: _kitchen,
    running: running,
    dismissed: dismissed,
    meals: [
      roast,
      Meal(
        id: 'sausage-and-mash',
        name: 'Sausage & mash',
        serve: DateTime(2026, 11, 25, 19),
        dishes: [
          _side('Pork sausages', Method.oven, temp: 200, prep: 5, cook: 30),
          _side('Mashed potatoes', Method.stovetop, prep: 10, cook: 25),
          _side('Onion gravy', Method.stovetop, prep: 10, cook: 30),
        ],
      ),
      Meal(
        id: 'salmon-traybake',
        name: 'Salmon traybake',
        serve: DateTime(2026, 11, 27, 19, 30),
        dishes: [
          _side('Lemon salmon', Method.oven, temp: 200, prep: 5, cook: 15),
          _side('Baby potatoes', Method.oven, temp: 200, prep: 10, cook: 40),
          _side(
            'Tenderstem broccoli',
            Method.oven,
            temp: 200,
            prep: 5,
            cook: 12,
          ),
        ],
      ),
      Meal(
        id: 'christmas-lunch',
        name: 'Christmas lunch',
        serve: DateTime(2026, 12, 25, 13),
        dishes: [
          _side(
            'Turkey crown',
            Method.oven,
            temp: 180,
            prep: 20,
            cook: 105,
            rest: 30,
          ),
          _dishes[1],
          _dishes[2],
          _side('Pigs in blankets', Method.oven, temp: 200, prep: 10, cook: 25),
          _side('Brussels sprouts', Method.stovetop, prep: 10, cook: 8),
        ],
      ),
    ],
  );
}

typedef _Device = ({
  Size size,
  double dpr,
  double top,
  double bottom,
  TargetPlatform platform,
});

const _devices = <String, _Device>{
  'ios-6.9': (
    size: Size(440, 956),
    dpr: 3.0,
    top: 62.0,
    bottom: 34.0,
    platform: TargetPlatform.iOS,
  ),
  'ios-6.5': (
    size: Size(414, 896),
    dpr: 3.0,
    top: 44.0,
    bottom: 34.0,
    platform: TargetPlatform.iOS,
  ),
  'play': (
    size: Size(412, 915),
    dpr: 3.0,
    top: 30.0,
    bottom: 24.0,
    platform: TargetPlatform.android,
  ),
  'ipad-13': (
    size: Size(1032, 1376),
    dpr: 2.0,
    top: 24.0,
    bottom: 20.0,
    platform: TargetPlatform.iOS,
  ),
};

const _screens = [
  '01-timeline',
  '02-dishes',
  '03-cooking',
  '04-add-dish',
  '05-meals',
];

Future<void> _loadFonts() async {
  final manifest = jsonDecode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List<dynamic>;
  for (final family in ['Fraunces', 'DM Sans', 'MaterialIcons']) {
    final entry = manifest.singleWhere((entry) => entry['family'] == family);
    final loader = FontLoader(family);
    for (final font in entry['fonts']) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

Future<void> _capture(
  WidgetTester tester,
  String screen,
  String deviceName,
  _Device device,
  Directory output,
) async {
  final running = screen == '03-cooking';
  final now = DateTime.now();
  expect(
    now,
    running
        ? DateTime(2026, 11, 22, 16, 58, 18)
        : DateTime(2026, 11, 22, 15, 47),
  );
  final book = _menu(running: running, now: now);
  final boundary = GlobalKey();
  final view = tester.view;
  view.devicePixelRatio = device.dpr;
  view.physicalSize = device.size * device.dpr;
  view.viewPadding = FakeViewPadding(
    top: device.top * device.dpr,
    bottom: device.bottom * device.dpr,
  );
  view.padding = view.viewPadding;

  final originalPlatform = debugDefaultTargetPlatformOverride;
  final originalShadows = debugDisableShadows;
  debugDefaultTargetPlatformOverride = device.platform;
  debugDisableShadows = false;
  try {
    // Start the image decodes outside the widget test's simulated time,
    // before the app can place its own pending image loads in the cache.
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(view),
        child: const SizedBox.shrink(),
      ),
    );
    final assetsContext = tester.element(find.byType(SizedBox));
    await tester.runAsync(() async {
      for (final asset in ['assets/timer.png', 'assets/dishes.png']) {
        await precacheImage(
          AssetImage(asset),
          assetsContext,
          onError: (error, stack) {
            Error.throwWithStackTrace(error, stack ?? StackTrace.current);
          },
        ).timeout(const Duration(seconds: 10));
      }
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: Simmer(initial: book, alerts: Alerts(), save: (_) async {}),
      ),
    );
    expect(
      Theme.of(tester.element(find.byType(Home))).platform,
      device.platform,
    );
    await tester.pumpAndSettle();

    final wide = device.size.width >= 860;
    final viewport = find.byType(SingleChildScrollView).first;
    final scroll = tester.widget<SingleChildScrollView>(viewport).controller!;

    Future<void> scrollTo(double offset) async {
      scroll.jumpTo(offset.clamp(0.0, scroll.position.maxScrollExtent));
      await tester.pumpAndSettle();
    }

    Future<void> showChart() async {
      await tester.tap(find.byTooltip('Chart view'));
      await tester.pumpAndSettle();
    }

    switch (screen) {
      case '01-timeline':
        if (!wide) {
          await tester.tap(find.text('Timeline'));
          await tester.pumpAndSettle();
        }
        await showChart();
        expect(find.text('Sunday Roast'), findsOneWidget);
        expect(find.text('Serve at'), findsOneWidget);
        if (deviceName == 'ios-6.5') {
          // Keep the full meal header visible and finish the carrot bar label
          // before the viewport edge.
          await scrollTo(12);
        }
      case '02-dishes':
        if (deviceName == 'ios-6.5') {
          // Leave breathing room below the app bar and finish the last
          // visible card's temperature line.
          await scrollTo(6);
        }
      case '03-cooking':
        const next = 'Put Roast potatoes in the oven';
        expect(find.text('Up next · $next'), findsOneWidget);
        expect(find.text('0:01:42'), findsOneWidget);
        final timeline = find.byType(Timeline);
        final rows = find.descendant(
          of: timeline,
          matching: find.textContaining(
            RegExp(r'^(Preheat|Prep|Put|Start|Take|Ready) '),
            findRichText: true,
          ),
        );
        final bottom = tester.getBottomLeft(viewport).dy;
        // Finish a partial row when the title still fits below the app bar.
        final offset = rows
            .evaluate()
            .map((text) {
              RenderBox? row;
              text.visitAncestorElements((ancestor) {
                if (ancestor.widget is! ColoredBox) return true;
                row = ancestor.findRenderObject()! as RenderBox;
                return false;
              });
              final box = row!;
              return box.localToGlobal(box.size.bottomLeft(Offset.zero)).dy -
                  bottom;
            })
            .firstWhere((offset) => offset >= 0, orElse: () => 0);
        if (offset > 0 && offset <= 20) {
          await scrollTo(offset);
        } else if (!wide && deviceName != 'ios-6.5') {
          // The entire row cannot fit here, but this clears the duration
          // label while retaining the space above the meal title.
          await scrollTo(15);
        }
        final upcoming = find.text(next, findRichText: true);
        expect(upcoming, findsOneWidget);
        expect(tester.getBottomLeft(upcoming).dy, lessThan(bottom));
      case '04-add-dish':
        if (wide) await showChart();
        await tester.tap(
          find.descendant(
            of: find.byType(DishCard),
            matching: find.text('Lemon roast chicken'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit dish'), findsOneWidget);
        expect(find.text('Save changes'), findsOneWidget);
        expect(
          tester.getBottomLeft(find.text('Save changes')).dy,
          lessThan(device.size.height - device.bottom),
        );
        expect(tester.testTextInput.isVisible, isFalse);
      case '05-meals':
        if (wide) {
          await showChart();
        } else if (deviceName != 'ios-6.5') {
          await scrollTo(20);
        }
        await tester.tap(
          wide ? find.text('My meals') : find.byTooltip('My meals'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Christmas lunch'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: device.dpr);
      try {
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        final folder = Directory('${output.path}/$deviceName')
          ..createSync(recursive: true);
        File('${folder.path}/$screen.png')
            .writeAsBytesSync(data.buffer.asUint8List());
        File('${folder.path}/$screen.json').writeAsStringSync(
          jsonEncode({
            'logicalWidth': device.size.width,
            'logicalHeight': device.size.height,
            'dpr': device.dpr,
            'top': device.top,
            'bottom': device.bottom,
            'clock': format.time(now).split(' ').first,
          }),
        );
      } finally {
        image.dispose();
      }
    });
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = originalPlatform;
    debugDisableShadows = originalShadows;
    view.reset();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final path = Platform.environment['SIMMER_CAPTURE_DIR'];
  if (path == null) {
    throw StateError(
      'Run tool/store_screenshots/render.sh to capture the store images.',
    );
  }
  final output = Directory(path);
  final capturesRunning = Platform.environment['SIMMER_CAPTURE_RUNNING'] == '1';
  setUpAll(_loadFonts);
  for (final MapEntry(key: name, value: device) in _devices.entries) {
    for (final screen in _screens.where(
      (screen) => (screen == '03-cooking') == capturesRunning,
    )) {
      testWidgets(
        '$name $screen',
        (tester) => _capture(tester, screen, name, device, output),
      );
    }
  }
}
