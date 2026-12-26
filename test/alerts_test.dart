import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simmer/alerts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final at = DateTime.now().toUtc().add(const Duration(hours: 1));
  final plan = [
    (at: at.add(const Duration(minutes: 3)), text: 'Serve'),
    (at: at, text: 'Take out potatoes'),
    (at: at.toLocal(), text: 'Finish beans'),
  ];

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    group(platform.name, () {
      final android = platform == TargetPlatform.android;
      final soundKey = android ? 'playSound' : 'presentSound';
      late Alerts alerts;
      late _Device device;

      setUp(() {
        debugDefaultTargetPlatformOverride = platform;
        if (android) {
          AndroidFlutterLocalNotificationsPlugin.registerWith();
        } else {
          IOSFlutterLocalNotificationsPlugin.registerWith();
        }
        device = _Device(android);
        messenger.setMockMethodCallHandler(channel, device.handle);
        alerts = Alerts();
      });

      tearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });

      test('initialization defers permission until a user action', () async {
        await alerts.init();
        expect(device.calls, ['initialize']);
        expect(await alerts.testSound(), isNull);
        expect(device.calls.last, 'show');
        expect(device.calls, isNot(contains('requestExactAlarmsPermission')));
      });

      test(
        'groups simultaneous steps into one UTC alert, then cancels',
        () async {
          expect(await alerts.start((_) => plan, sound: true), isNull);
          expect(device.pending, hasLength(2));
          final first = device.pending.first;
          expect(first['body'], 'Take out potatoes\nFinish beans');
          expect(first['timeZoneName'], 'Etc/UTC');
          expect(DateTime.parse(first['scheduledDateTimeISO8601']), at);
          expect(first['platformSpecifics'][soundKey], isTrue);
          if (android) {
            expect(first['platformSpecifics']['scheduleMode'], 'alarmClock');
          }
          await alerts.stop();
          expect(device.pending, isEmpty);
        },
      );

      test(
        'start now resolves times after permission and keeps the full interval',
        () async {
          late DateTime ready;
          final error = await alerts.start((now) {
            expect(
              device.calls,
              contains(
                android ? 'requestExactAlarmsPermission' : 'checkPermissions',
              ),
            );
            ready = now;
            return [
              (at: now, text: 'Start'),
              (at: now.add(const Duration(minutes: 1)), text: 'Finish'),
            ];
          }, sound: true);
          expect(error, isNull);
          expect(
            DateTime.parse(device.pending.single['scheduledDateTimeISO8601']),
            ready.toUtc().add(const Duration(minutes: 1)),
          );
        },
      );

      test('a missed start cannot silently shorten a scheduled cook', () async {
        final error = await alerts.start(
          (now) => [
            (at: now.subtract(const Duration(seconds: 15)), text: 'Start'),
            (at: now.add(const Duration(seconds: 45)), text: 'Finish'),
          ],
          sound: true,
        );
        expect(error, contains('first step has passed'));
        expect(device.calls, isNot(contains('zonedSchedule')));
      });

      test('silent timers disable the native sound', () async {
        expect(await alerts.start((_) => plan, sound: false), isNull);
        expect(device.pending.first['platformSpecifics'][soundKey], isFalse);
      });

      test('permission denial leaves nothing scheduled', () async {
        device.notifications = false;
        expect(await alerts.start((_) => plan, sound: true), isNotNull);
        expect(device.calls, isNot(contains('zonedSchedule')));
      });

      if (android) {
        test('refuses to substitute inexact timers', () async {
          device.exactAlarms = false;
          expect(await alerts.start((_) => plan, sound: true), isNotNull);
          expect(device.calls, isNot(contains('zonedSchedule')));
        });
      } else {
        test('refuses more than 64 unique times before scheduling', () async {
          final many = List.generate(
            65,
            (i) => (at: at.add(Duration(minutes: i)), text: 'Step $i'),
          );
          expect(await alerts.start((_) => many, sound: false), contains('64'));
          expect(device.calls, isNot(contains('zonedSchedule')));
        });
      }

      test('rolls back when the device drops a scheduled alert', () async {
        device.dropLast = true;
        expect(await alerts.start((_) => plan, sound: false), isNotNull);
        expect(device.calls.last, 'cancelAll');
        expect(device.pending, isEmpty);
      });

      test(
        'cold stop fails visibly and retries after initialization recovers',
        () async {
          device.available = false;
          await expectLater(alerts.stop(), throwsStateError);
          device.available = true;
          await alerts.stop();
          expect(device.calls, ['initialize', 'initialize', 'cancelAll']);
        },
      );
    });
  }
}

// Exercise the real plugin's serialization and stub just the OS boundary.
class _Device {
  _Device(this.android);

  final bool android;
  final calls = <String>[];
  final pending = <Map<dynamic, dynamic>>[];
  bool notifications = true;
  bool exactAlarms = true;
  bool dropLast = false;
  bool available = true;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'initialize':
        if (!available) throw PlatformException(code: 'unavailable');
        // iOS returns false when permission requests were deferred.
        return android;
      case 'requestPermissions':
      case 'requestNotificationsPermission':
        return notifications;
      case 'requestExactAlarmsPermission':
        return exactAlarms;
      case 'checkPermissions':
        return {
          'isEnabled': true,
          'isAlertEnabled': true,
          'isSoundEnabled': true,
        };
      case 'getNotificationChannels':
        return [];
      case 'cancelAll':
        pending.clear();
        return null;
      case 'zonedSchedule':
        pending.add(call.arguments);
        return null;
      case 'pendingNotificationRequests':
        return dropLast ? pending.take(1).toList() : pending;
      case 'show':
        return null;
      default:
        throw UnsupportedError(call.method);
    }
  }
}
