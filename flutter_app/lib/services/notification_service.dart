import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/medication.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  final StreamController<String?> _actionStream =
      StreamController<String?>.broadcast();
  Stream<String?> get onNotificationTap => _actionStream.stream;

  bool _initialized = false;

  static const String _channelId = 'dawai_med_alarms_v1';
  static const String _channelName = 'تنبيهات مواعيد الدواء';
  static const String _channelDesc =
      'إشعارات يومية دقيقة لتذكير المريض بمواعيد شرب الدواء';

  Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        _actionStream.add(response.payload);
      },
    );

    await _createChannel();
    _initialized = true;
  }

  Future<void> _createChannel() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return;

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    await androidPlugin.createNotificationChannel(channel);
  }

  Future<bool> requestPermissions() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;

    final notifGranted =
        await androidPlugin.requestNotificationsPermission() ?? true;
    try {
      await androidPlugin.requestExactAlarmsPermission();
    } catch (_) {}
    return notifGranted;
  }

  NotificationDetails _buildDetails({bool soundEnabled = true}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.high,
        playSound: soundEnabled,
        enableVibration: true,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
      ),
    );
  }

  Future<void> showTestNotification({bool soundEnabled = true}) async {
    await init();
    await _plugin.show(
      id: 999001,
      title: '💊 حان موعد دوائك (تجربة)',
      body: 'هذا مثال لرسالة التذكير التي ستصلك على الهاتف حتى عند إغلاق التطبيق.',
      notificationDetails: _buildDetails(soundEnabled: soundEnabled),
      payload: 'test',
    );
  }

  Future<void> scheduleSnoozeNotification({
    required Medication med,
    required String doseKey,
    int minutes = 15,
    bool soundEnabled = true,
  }) async {
    await init();
    final target = tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes));
    final id = (doseKey.hashCode & 0x7FFFFFFF);
    await _scheduleWithFallback(
      id: id,
      title: '⏰ تذكير مؤجّل: ${med.name}',
      body: '${med.dosage} • ${med.meal.labelAr}${med.note.isNotEmpty ? ' — ${med.note}' : ''}',
      scheduledDate: target,
      soundEnabled: soundEnabled,
      payload: doseKey,
      repeatDaily: false,
    );
  }

  Future<void> rescheduleAllMedications(
    List<Medication> medications, {
    bool soundEnabled = true,
  }) async {
    await init();
    await _plugin.cancelAll();

    final today = todayDateStr();
    final now = tz.TZDateTime.now(tz.local);

    for (final med in medications) {
      if (med.paused) continue;
      final times = med.timesForDate(today);
      for (final timeStr in times) {
        final parts = timeStr.split(':');
        final hour = int.tryParse(parts[0]) ?? 8;
        final minute = int.tryParse(parts[1]) ?? 0;

        var scheduled = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day,
          hour,
          minute,
        );
        if (scheduled.isBefore(now)) {
          scheduled = scheduled.add(const Duration(days: 1));
        }

        final id = ('${med.id}_$timeStr'.hashCode & 0x7FFFFFFF);
        await _scheduleWithFallback(
          id: id,
          title: '💊 موعد دواء: ${med.name}',
          body:
              '${med.dosage} • ${med.meal.labelAr}${med.note.isNotEmpty ? ' — ${med.note}' : ''}',
          scheduledDate: scheduled,
          soundEnabled: soundEnabled,
          payload: '${today}__${med.id}__$timeStr',
          repeatDaily: true,
        );
      }
    }
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required bool soundEnabled,
    required String payload,
    required bool repeatDaily,
  }) async {
    final details = _buildDetails(soundEnabled: soundEnabled);
    final match = repeatDaily ? DateTimeComponents.time : null;
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: match,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Exact alarm unavailable, falling back to inexact: $e');
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: match,
          payload: payload,
        );
      } catch (_) {}
    }
  }
}
