import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';

/// The permission calls the pages need.
typedef ReminderPermissions = ({
  Future<bool> Function() requestNotifications,
  Future<bool> Function() canBeExact,
  Future<void> Function() requestExact,
});

typedef Reminder = ({
  int id,
  int cartId,
  DateTime at,
  String title,
  String body,
});

/// The reminders still ahead of [now]: 10 PM the night before, then 2 hours
/// and 1 hour before shopping.
List<Reminder> plannedReminders(List<Cart> carts, DateTime now) {
  final result = <Reminder>[];
  for (final c in carts) {
    final w = c.when;
    final slots = [
      (DateTime(w.year, w.month, w.day - 1, 22), 'Shopping tomorrow'),
      (w.subtract(const Duration(hours: 2)), 'Shopping in 2 hours'),
      (w.subtract(const Duration(hours: 1)), 'Shopping in 1 hour'),
    ];
    final used = <DateTime>{};
    for (final (n, (at, body)) in slots.indexed) {
      if (!at.isAfter(now) || !used.add(at)) continue;
      result.add((
        // Stable per cart and slot, and within Android's 32-bit range.
        id: c.id % 700000000 * 3 + n,
        cartId: c.id,
        at: at,
        title: c.name,
        body: body,
      ));
    }
  }
  return result;
}

class Reminders {
  Reminders({required this.onOpenCart});

  final void Function(int cartId) onOpenCart;
  final _plugin = FlutterLocalNotificationsPlugin();
  late final Future<void> _ready = _init();
  Future<void> _queue = Future.value();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _init() => _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    ),
    onDidReceiveNotificationResponse: (r) => _open(r.payload),
  );

  void _open(String? payload) {
    final id = int.tryParse(payload ?? '');
    if (id != null) onOpenCart(id);
  }

  /// Opens the cart if a tapped reminder started the app.
  Future<void> handleLaunch() async {
    try {
      await _ready;
      final d = await _plugin.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp ?? false) {
        _open(d!.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('Reading launch details failed: $e');
    }
  }

  /// Returns false when the user has turned notifications off.
  Future<bool> requestPermission() async {
    await _ready;
    return await _android?.requestNotificationsPermission() ?? true;
  }

  /// Whether reminders may fire at the exact minute.
  Future<bool> canBeExact() async {
    await _ready;
    return await _android?.canScheduleExactNotifications() ?? true;
  }

  /// Opens the Android setting and returns once the user comes back.
  Future<void> requestExact() async {
    await _ready;
    await _android?.requestExactAlarmsPermission();
  }

  Future<void> sync(List<Cart> active) {
    final planned = plannedReminders(active, DateTime.now());
    return _queue = _queue.then((_) async {
      try {
        await _ready;
        await _plugin.cancelAllPendingNotifications();
        final exact = await _android?.canScheduleExactNotifications() ?? false;
        for (final r in planned) {
          await _plugin.zonedSchedule(
            id: r.id,
            title: r.title,
            body: r.body,
            payload: '${r.cartId}',
            scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                'shopping',
                'Shopping reminders',
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
            androidScheduleMode: exact
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      } catch (e) {
        debugPrint('Scheduling reminders failed: $e');
      }
    });
  }
}
