import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Resolve relative times only once the user has finished the permission prompts.
typedef TimerEvents = List<({DateTime at, String text})> Function(
  DateTime readyAt,
);

/// Native timers for the one active meal. Opening the planner never requests
/// permissions or changes timers that are already scheduled on the device.
class Alerts {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _allowNotifications =
      'Enable notifications for Simmer in your device settings, then try again.';
  static const _allowSound =
      'Enable notification sounds for Simmer in your device settings, or turn off sound in Simmer.';

  Future<void> init() async {
    if (_ready ||
        kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_cooking_timer'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    try {
      // On iOS the return value reflects permission, which we defer to Start.
      final result = await _plugin.initialize(settings: settings);
      _ready = defaultTargetPlatform == TargetPlatform.iOS || result == true;
    } catch (error) {
      // Leave the meal planner usable. A later Start can retry initialization.
      debugPrint('Could not initialize notifications: $error');
    }
  }

  // Android fixes sound behavior per channel at creation time.
  String _channelId(bool sound) => sound ? 'timers' : 'timers_quiet';

  Future<String?> _permissions({
    required bool sound,
    required bool schedule,
  }) async {
    await init();
    if (!_ready) {
      return 'Device notifications are unavailable. Try again on Android or iOS.';
    }

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      if (await android.requestNotificationsPermission() != true) {
        return _allowNotifications;
      }
      final channels = await android.getNotificationChannels();
      for (final channel in channels ?? <AndroidNotificationChannel>[]) {
        if (channel.id != _channelId(sound)) continue;
        if (channel.importance == Importance.none) {
          return 'Enable “${channel.name}” in Simmer’s notification settings.';
        }
        if (sound &&
            (!channel.playSound ||
                channel.importance.value <
                    Importance.defaultImportance.value)) {
          return _allowSound;
        }
      }
      if (schedule && await android.requestExactAlarmsPermission() != true) {
        return 'Allow Alarms & reminders for Simmer in Android settings to start timers.';
      }
      return null;
    }

    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()!;
    if (await ios.requestPermissions(alert: true, sound: true) != true) {
      return _allowNotifications;
    }
    final permissions = await ios.checkPermissions();
    if (permissions?.isAlertEnabled != true) return _allowNotifications;
    if (sound && permissions?.isSoundEnabled != true) return _allowSound;
    return null;
  }

  NotificationDetails _details(String body, bool sound) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId(sound),
      sound ? 'Cooking timers' : 'Silent cooking timers',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      playSound: sound,
      silent: !sound,
      styleInformation: BigTextStyleInformation(body),
    ),
    iOS: DarwinNotificationDetails(presentSound: sound),
  );

  Future<String?> testSound() async {
    try {
      final error = await _permissions(sound: true, schedule: false);
      if (error != null) return error;
      const body = 'This is how your cooking timers will sound.';
      await _plugin.show(
        id: 0,
        title: 'Test timer',
        body: body,
        notificationDetails: _details(body, true),
      );
      return null;
    } catch (error) {
      debugPrint('Could not test notifications: $error');
      return 'Could not play a test alert. Check your notification settings.';
    }
  }

  Future<String?> start(TimerEvents events, {required bool sound}) async {
    try {
      final error = await _permissions(sound: sound, schedule: true);
      if (error != null) return error;

      final now = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().millisecondsSinceEpoch,
      );
      // One notification per instant avoids simultaneous sounds and keeps all
      // steps due together visible when the phone is locked.
      final grouped = <DateTime, List<String>>{};
      for (final event in events(now)) {
        if (event.at.isBefore(now)) {
          return 'The first step has passed. Choose a later serving time or start now.';
        }
        (grouped[event.at.toUtc()] ??= []).add(event.text);
      }
      final times = grouped.keys.where((at) => at.isAfter(now)).toList()
        ..sort();
      if (times.isEmpty) return 'Choose a later serving time to start timers.';
      if (defaultTargetPlatform == TargetPlatform.iOS && times.length > 64) {
        return 'iOS can schedule up to 64 alerts. Combine some steps or remove dishes.';
      }

      await _plugin.cancelAll();
      for (final (index, at) in times.indexed) {
        if (!at.isAfter(DateTime.now())) continue;
        final lines = grouped[at]!;
        final body = lines.join('\n');
        await _plugin.zonedSchedule(
          id: index + 1,
          title: lines.length == 1
              ? 'Cooking timer'
              : '${lines.length} cooking steps',
          body: body,
          scheduledDate: tz.TZDateTime.from(at, tz.UTC),
          notificationDetails: _details(body, sound),
          androidScheduleMode: AndroidScheduleMode.alarmClock,
        );
      }

      // The platform can silently discard a request. Check each expected ID
      // before the UI reports success, ignoring any steps already delivered.
      final pending = (await _plugin.pendingNotificationRequests())
          .map((item) => item.id)
          .toSet();
      for (final (index, at) in times.indexed) {
        if (at.isAfter(DateTime.now()) && !pending.contains(index + 1)) {
          throw StateError('Timer ${index + 1} was not scheduled.');
        }
      }
      return null;
    } catch (error) {
      debugPrint('Could not schedule timers: $error');
      try {
        await stop();
      } catch (error) {
        return 'Some timers may still be scheduled. Check your device notifications.';
      }
      return 'Could not schedule all timers. Check notification permissions and try again.';
    }
  }

  Future<void> stop() async {
    await init();
    if (!_ready) throw StateError('Could not access device notifications.');
    await _plugin.cancelAll();
  }
}
