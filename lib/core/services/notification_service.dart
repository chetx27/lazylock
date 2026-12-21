import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/core/services/reminder_scheduler.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

/// Top-level background entry point for Android notification shade actions
/// (`Mark Done`, `Snooze 30m`) when the app is terminated or backgrounded.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.handleBackgroundAction(response);
}

class NotificationPayload {
  const NotificationPayload({
    required this.kind,
    this.taskId,
  });

  final ReminderKind kind;
  final String? taskId;

  String encode() => jsonEncode({
        'kind': kind.name,
        if (taskId != null) 'taskId': taskId,
      });

  static NotificationPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final kindName = map['kind'] as String?;
      final kind = ReminderKind.values.firstWhere(
        (k) => k.name == kindName,
        orElse: () => ReminderKind.due,
      );
      return NotificationPayload(
        kind: kind,
        taskId: map['taskId'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

class NotificationActionEvent {
  const NotificationActionEvent({
    required this.actionId,
    required this.payload,
  });

  final String? actionId;
  final NotificationPayload? payload;
}

/// Manages timezone initialization, Android notification channels,
/// deterministic scheduling, and interactive shade action handling.
class NotificationService {
  NotificationService._({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static final NotificationService instance = NotificationService._();

  static const String actionMarkDone = 'mark_done';
  static const String actionSnooze30m = 'snooze_30m';
  static const String actionUnlock = 'unlock_focus';

  static const String channelRemindersId = 'lazylock_reminders_v1';
  static const String channelDigestId = 'lazylock_digest_v1';
  static const int testNotificationId = 900099;

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<NotificationActionEvent> _actionStream =
      StreamController<NotificationActionEvent>.broadcast();

  bool _initialized = false;
  bool _timezonesInitialized = false;

  Stream<NotificationActionEvent> get actionStream => _actionStream.stream;
  FlutterLocalNotificationsPlugin get plugin => _plugin;

  Future<void> ensureTimezonesConfigured() async {
    if (!_timezonesInitialized) {
      tz_data.initializeTimeZones();
      _timezonesInitialized = true;
    }
    try {
      final tzName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzName));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    await ensureTimezonesConfigured();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        _actionStream.add(
          NotificationActionEvent(
            actionId: response.actionId,
            payload: NotificationPayload.decode(response.payload),
          ),
        );
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          channelRemindersId,
          'Task Reminders',
          description: 'Time-sensitive due nudges and Last Call alerts.',
          importance: Importance.high,
          enableVibration: true,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          channelDigestId,
          'Night Check Digest',
          description: 'Single evening summary of open tasks before midnight.',
          importance: Importance.defaultImportance,
        ),
      );
    }

    _initialized = true;
  }

  /// Replaces all currently scheduled LazyLock reminders with [plan].
  Future<void> syncPlan(ReminderPlan plan) async {
    if (!_initialized) {
      await initialize();
    } else {
      await ensureTimezonesConfigured();
    }

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await android?.canScheduleExactNotifications() ?? false;
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.cancelAll();

    for (final reminder in plan.reminders) {
      final scheduledTz = tz.TZDateTime.from(reminder.fireAtLocal, tz.local);
      final actions = <AndroidNotificationAction>[];

      if (reminder.taskId != null) {
        actions.add(
          const AndroidNotificationAction(
            actionMarkDone,
            'Mark Done',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        );
        if (reminder.allowSnoozeAction) {
          actions.add(
            const AndroidNotificationAction(
              actionSnooze30m,
              'Snooze 30m',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          );
        } else if (reminder.isLockedUnlockPrompt) {
          actions.add(
            const AndroidNotificationAction(
              actionUnlock,
              'Unlock (2m Focus)',
              showsUserInterface: true,
              cancelNotification: true,
            ),
          );
        }
      }

      final isDigest = reminder.kind == ReminderKind.nightCheckDigest;
      final androidDetails = AndroidNotificationDetails(
        isDigest ? channelDigestId : channelRemindersId,
        isDigest ? 'Night Check Digest' : 'Task Reminders',
        channelDescription: isDigest
            ? 'Single evening summary of open tasks before midnight.'
            : 'Time-sensitive due nudges and Last Call alerts.',
        importance: isDigest ? Importance.defaultImportance : Importance.high,
        priority: isDigest ? Priority.defaultPriority : Priority.high,
        category: AndroidNotificationCategory.reminder,
        actions: actions,
      );

      await _plugin.zonedSchedule(
        reminder.notificationId,
        reminder.title,
        reminder.body,
        scheduledTz,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: NotificationPayload(
          kind: reminder.kind,
          taskId: reminder.taskId,
        ).encode(),
      );
    }
  }

  /// Schedules a 5-second diagnostic reminder to verify shade actions on device.
  Future<void> scheduleTestReminderIn5Seconds(Task? sampleTask) async {
    if (!_initialized) {
      await initialize();
    } else {
      await ensureTimezonesConfigured();
    }

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await android?.canScheduleExactNotifications() ?? false;
    final fireAt = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));

    final actions = <AndroidNotificationAction>[
      if (sampleTask != null) ...[
        const AndroidNotificationAction(
          actionMarkDone,
          'Mark Done',
          showsUserInterface: false,
          cancelNotification: true,
        ),
        if (sampleTask.snoozeCount < 3 && !sampleTask.isSnoozeLocked)
          const AndroidNotificationAction(
            actionSnooze30m,
            'Snooze 30m',
            showsUserInterface: false,
            cancelNotification: true,
          ),
      ],
    ];

    await _plugin.zonedSchedule(
      testNotificationId,
      sampleTask != null
          ? 'Test nudge: ${sampleTask.title}'
          : 'LazyLock test reminder',
      sampleTask != null
          ? 'Tap Mark Done or Snooze 30m right from the shade.'
          : 'Smart reminders are armed and respecting Quiet Hours.',
      fireAt,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelRemindersId,
          'Task Reminders',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          actions: actions,
        ),
      ),
      androidScheduleMode: canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: NotificationPayload(
        kind: ReminderKind.due,
        taskId: sampleTask?.id,
      ).encode(),
    );
  }

  /// Syncs all pending reminders directly from Drift (safe in any isolate).
  Future<void> syncFromDatabase(AppDatabase db) async {
    final activeTasks = await db.getActiveTasks();
    final settings = await db.getUserSettings();
    final nowLocal = DateTime.now();
    final nowUtc = nowLocal.toUtc();

    final lcCache = await db.getStreakCache(StreakProvider.leetcode);
    final ghCache = await db.getStreakCache(StreakProvider.github);
    final lcDone = lcCache != null &&
        lcCache.isCompletedToday &&
        StreakResetCalculator.isVerifiedWithinCurrentDay(
          provider: StreakProvider.leetcode,
          lastVerifiedAtUtc: lcCache.lastVerifiedAtUtc,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
        );
    final ghDone = ghCache != null &&
        ghCache.isCompletedToday &&
        StreakResetCalculator.isVerifiedWithinCurrentDay(
          provider: StreakProvider.github,
          lastVerifiedAtUtc: ghCache.lastVerifiedAtUtc,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
        );

    final plan = ReminderScheduler.buildPlan(
      activeTasks: activeTasks,
      settings: settings,
      nowLocal: nowLocal,
      leetcodeCompletedToday: lcDone,
      githubCompletedToday: ghDone,
    );
    await syncPlan(plan);
  }

  static Future<void> handleBackgroundAction(
    NotificationResponse response,
  ) async {
    final payload = NotificationPayload.decode(response.payload);
    final taskId = payload?.taskId;
    if (taskId == null) return;

    final db = AppDatabase.open();
    try {
      final task = await db.getTaskById(taskId);
      if (task == null) return;

      final nowUtc = DateTime.now().toUtc();
      if (response.actionId == actionMarkDone) {
        await db.markTaskCompleted(task.id, nowUtc);
      } else if (response.actionId == actionSnooze30m) {
        if (task.snoozeCount < 3 && !task.isSnoozeLocked) {
          final settings = await db.getUserSettings();
          final baseUtc = task.dueAtUtc.toUtc().isAfter(nowUtc)
              ? task.dueAtUtc.toUtc()
              : nowUtc;
          final rawLocal = baseUtc.add(const Duration(minutes: 30)).toLocal();
          final adjusted = QuietHoursCalculator.deferForSettings(
            rawLocal,
            settings,
          );
          final nextSnoozeCount = task.snoozeCount + 1;
          await db.snoozeTask(
            logId: const Uuid().v4(),
            taskId: task.id,
            previousDueAtUtc: task.dueAtUtc,
            newDueAtUtc: adjusted.fireAtLocal.toUtc(),
            nextSnoozeCount: nextSnoozeCount,
            isLocked: nextSnoozeCount >= 3,
            loggedAtUtc: nowUtc,
          );
        }
      }

      await instance.syncFromDatabase(db);
    } finally {
      await db.close();
    }
  }
}
