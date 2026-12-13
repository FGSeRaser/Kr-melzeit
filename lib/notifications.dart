import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'logic.dart';
import 'store.dart';

/// Lokale Erinnerungen (Mahlzeit, Termine).
class Notifier {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const int feedingId = 1;
  static const int testId = 99;
  static bool _ready = false;

  static Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
    } catch (_) {}
    for (final icon in ['ic_stat_baby', '@mipmap/ic_launcher']) {
      try {
        await _plugin.initialize(
          InitializationSettings(android: AndroidInitializationSettings(icon)),
          onDidReceiveNotificationResponse: _onResponse,
        );
        _ready = true;
        return;
      } catch (_) {}
    }
  }

  static void _onResponse(NotificationResponse r) {
    if (r.actionId == 'snooze') {
      AppStore.instance.snooze(15);
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// Fragt Benachrichtigungen und genaue Wecker-Zeiten an.
  static Future<void> requestPermissions() async {
    final a = _android;
    if (a == null) return;
    try {
      await a.requestNotificationsPermission();
      final exact = await a.canScheduleExactNotifications() ?? false;
      if (!exact) await a.requestExactAlarmsPermission();
    } catch (_) {}
  }

  static Future<bool> canExact() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> notificationsAllowed() async {
    try {
      return await _android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  static NotificationDetails _feedingDetails(String mode) {
    final actions = [
      const AndroidNotificationAction('snooze', '+15 Min',
          showsUserInterface: true, cancelNotification: true),
    ];
    switch (mode) {
      case 'leise':
        return NotificationDetails(
          android: AndroidNotificationDetails(
            'mahlzeit_leise',
            'Mahlzeit (leise)',
            channelDescription: 'Leise Erinnerung an die nächste Mahlzeit',
            importance: Importance.low,
            priority: Priority.low,
            playSound: false,
            enableVibration: false,
            actions: actions,
          ),
        );
      case 'wecker':
        return NotificationDetails(
          android: AndroidNotificationDetails(
            'mahlzeit_wecker',
            'Mahlzeit (Wecker)',
            channelDescription: 'Klingelt wie ein Wecker, auch bei gesperrtem Handy',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            enableVibration: true,
            actions: actions,
          ),
        );
      default:
        return NotificationDetails(
          android: AndroidNotificationDetails(
            'mahlzeit_normal',
            'Mahlzeit',
            channelDescription: 'Erinnerung an die nächste Mahlzeit',
            importance: Importance.high,
            priority: Priority.high,
            actions: actions,
          ),
        );
    }
  }

  static const NotificationDetails _apptDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'termine',
      'Termine',
      channelDescription: 'Erinnerung an U-Untersuchungen und eigene Termine',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  static Future<void> _schedule(int id, String title, String body,
      DateTime at, NotificationDetails details,
      {bool alarm = false}) async {
    if (!_ready) return;
    final when = tz.TZDateTime.from(at.toUtc(), tz.UTC);
    final exact = await canExact();
    final mode = !exact
        ? AndroidScheduleMode.inexactAllowWhileIdle
        : alarm
            ? AndroidScheduleMode.alarmClock
            : AndroidScheduleMode.exactAllowWhileIdle;
    try {
      await _plugin.zonedSchedule(id, title, body, when, details,
          androidScheduleMode: mode);
    } catch (_) {
      try {
        await _plugin.zonedSchedule(id, title, body, when, details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (_) {}
    }
  }

  static Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id);
    } catch (_) {}
  }

  static Future<void> scheduleFeeding({
    required DateTime at,
    required DateTime mealTime,
    required String name,
    required String mode,
    required bool preWarn,
  }) async {
    final title =
        preWarn ? 'Gleich ist Mahlzeit 🍼' : 'Zeit für die nächste Mahlzeit 🍼';
    final body = preWarn
        ? '$name hat um ${fmtTime(mealTime)} Uhr wieder Hunger – Zeit, alles vorzubereiten.'
        : '$name hat wahrscheinlich bald Hunger (geplant: ${fmtTime(mealTime)} Uhr).';
    await _schedule(feedingId, title, body, at, _feedingDetails(mode),
        alarm: mode == 'wecker');
  }

  static Future<void> scheduleSnooze(String name, String mode, DateTime at) =>
      _schedule(feedingId, 'Erinnerung 🍼', 'Denk an die Mahlzeit von $name.',
          at, _feedingDetails(mode),
          alarm: mode == 'wecker');

  /// Erinnerung am Vorabend um 18 Uhr, sonst 2 Stunden vorher.
  static Future<void> scheduleAppointment(
      int id, String title, DateTime when) async {
    await cancel(id);
    final now = DateTime.now();
    var at = DateTime(when.year, when.month, when.day - 1, 18, 0);
    var body = 'Morgen um ${fmtTime(when)} Uhr: $title';
    if (!at.isAfter(now)) {
      at = when.subtract(const Duration(hours: 2));
      body = 'Heute um ${fmtTime(when)} Uhr: $title';
    }
    if (!at.isAfter(now)) return;
    await _schedule(id, 'Termin-Erinnerung 📅', body, at, _apptDetails);
  }

  static Future<void> showTest(String mode) async {
    if (!_ready) return;
    try {
      await _plugin.show(testId, 'So sieht die Erinnerung aus 🍼',
          'Krümelzeit meldet sich, wenn die nächste Mahlzeit ansteht.',
          _feedingDetails(mode));
    } catch (_) {}
  }
}
