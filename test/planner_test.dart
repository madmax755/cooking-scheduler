import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Step;
import 'package:simmer/alerts.dart';
import 'package:simmer/book.dart';
import 'package:simmer/format.dart';
import 'package:simmer/main.dart';
import 'package:simmer/model.dart';

class TestAlerts extends Alerts {
  List<({DateTime at, String text})> pending = [];
  String? failure;
  DateTime? readyAt;
  @override
  Future<String?> start(TimerEvents events, {required bool sound}) async {
    if (failure == null) pending = events(readyAt ?? DateTime.now());
    return failure;
  }

  @override
  Future<void> stop() async => pending.clear();
}

void main() {
  late TestAlerts alerts;
  late Book book;
  setUp(() {
    alerts = TestAlerts();
    book = Book(
      meals: [
        example().copyWith(serve: DateTime.now().add(const Duration(hours: 3))),
      ],
    );
  });
  Future<void> render(WidgetTester tester, {double width = 390}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 880);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Simmer(
        initial: book,
        alerts: alerts,
        save: (next) async => book = Book.decode(next.encode()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label).last;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('phone opens a meal and switches to the chart', (tester) async {
    await render(tester, width: 320);
    expect(find.text('Sunday Roast'), findsOneWidget);
    await tap(tester, 'Timeline');
    expect(find.text('Ready to serve!', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('Chart view'));
    await tester.pumpAndSettle();
    expect(find.text('Roast chicken'), findsOneWidget);
    await tap(tester, 'Roast chicken');
    expect(find.textContaining('200°C'), findsWidgets);
  });
  testWidgets('edit cook time and reload local state', (tester) async {
    await render(tester, width: 1100);
    await tap(tester, 'Roast chicken');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Cook time'),
      '90',
    );
    await tap(tester, 'Save changes');
    expect(book.meal.dishes.first.cook, 90);
    expect(find.text('2h total'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await render(tester);
    expect(find.text('1h 30m cook · 15 min rest'), findsOneWidget);
  });
  testWidgets('start, restore and cancel a scheduled meal', (tester) async {
    await render(tester);
    await tap(tester, 'Start timers');
    expect(
      alerts.pending.first.at,
      book.meal.serve.subtract(const Duration(minutes: 105)),
    );
    expect(alerts.pending.last.at, book.meal.serve);
    expect(book.running, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await render(tester);
    await tap(tester, 'Stop timers');
    await tap(tester, 'Stop timers');
    expect(alerts.pending, isEmpty);
    expect(book.running, isFalse);
  });
  testWidgets('permission denial leaves the plan editable', (tester) async {
    alerts.failure = 'Enable alerts.';
    await render(tester);
    await tap(tester, 'Start timers');
    expect(book.running, isFalse);
    expect(find.text('Enable alerts.'), findsOneWidget);
    expect(find.text('Add dish'), findsOneWidget);
  });
  testWidgets('add a dish to a new no-oven meal and start immediately', (
    tester,
  ) async {
    book = book.copyWith(kitchen: const Kitchen(ovens: 0));
    await render(tester);
    await tester.tap(find.byTooltip('My meals'));
    await tester.pumpAndSettle();
    await tap(tester, 'New meal');
    await tester.enterText(find.byType(TextFormField), 'Breakfast');
    await tap(tester, 'Create meal');
    await tap(tester, 'Add dish');
    await tester.enterText(find.byType(TextFormField).first, 'Eggs');
    await tap(tester, 'Add dish');
    expect(book.meal.dishes.single.method, Method.stovetop);
    await tap(tester, 'Serve at');
    final afterPrompts = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
    );
    alerts.readyAt = afterPrompts;
    await tester.tap(find.textContaining('Start now'));
    await tester.pumpAndSettle();
    expect(book.running, isTrue);
    expect(alerts.pending.first.at, afterPrompts);
    expect(book.meal.serve, afterPrompts.add(const Duration(minutes: 30)));
    await tap(tester, 'Got it');
    expect(book.dismissed, isPositive);
  });
}
