import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:timezone/timezone.dart' as tz;

/// Schedules agenda alarms as the phone's own notifications, so they fire
/// even when Kairos is closed (and are restored after a reboot).
final class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;
  bool _permissionsRequested = false;

  /// Alarms ring on the alarm sound stream, like an alarm clock, so they're
  /// heard even when the phone is set to silent, and they vibrate.
  ///
  /// Android fixes a channel's sound once it exists, so changing how alarms
  /// sound needs a new channel id ([_legacyChannelIds] are removed).
  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'agenda_alarms_v2',
      'Agenda alarms',
      channelDescription: 'Rings for agenda items at their set time.',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      category: AndroidNotificationCategory.alarm,
    ),
  );

  static const _legacyChannelIds = ['agenda_alarms'];

  /// Sets up the notifications plugin. Call once at startup.
  static Future<LocalReminderScheduler> initialize() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
    );
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    for (final id in _legacyChannelIds) {
      await android?.deleteNotificationChannel(channelId: id);
    }
    return LocalReminderScheduler._(plugin);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  /// Asks to show notifications (a prompt on Android 13 and later); returns
  /// whether they're allowed.
  Future<bool> requestPermission() async {
    _permissionsRequested = true;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// Whether Kairos may show notifications.
  Future<bool> areEnabled() async =>
      await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<void> schedule(AgendaItem item) async {
    final android = _android;
    // Ask only once an alarm is actually set (Android 13+ shows a prompt).
    if (!_permissionsRequested) await requestPermission();
    final exact = await android?.canScheduleExactNotifications() ?? false;

    await _plugin.zonedSchedule(
      id: item.id!,
      title: item.title,
      body: item.notes.isEmpty ? null : item.notes,
      // An absolute instant: the local due time converted once, so no time
      // zone database is needed.
      scheduledDate: tz.TZDateTime.from(item.dueAt!, tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> cancel(int itemId) => _plugin.cancel(id: itemId);
}
