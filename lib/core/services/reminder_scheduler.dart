import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/date_formatters.dart';

enum ReminderKind {
  due,
  followUpNudge,
  lastCall,
  nightCheckDigest,
}

/// Pure representation of one scheduled Android local notification.
class ScheduledReminder {
  const ScheduledReminder({
    required this.notificationId,
    required this.kind,
    required this.fireAtLocal,
    required this.title,
    required this.body,
    this.taskId,
    this.allowSnoozeAction = false,
    this.isLockedUnlockPrompt = false,
    this.wasDeferredFromQuietHours = false,
  });

  final int notificationId;
  final ReminderKind kind;
  final DateTime fireAtLocal;
  final String title;
  final String body;
  final String? taskId;
  final bool allowSnoozeAction;
  final bool isLockedUnlockPrompt;
  final bool wasDeferredFromQuietHours;
}

class ReminderPlan {
  const ReminderPlan({
    required this.reminders,
    required this.droppedLastCallAsSuperseded,
  });

  final List<ScheduledReminder> reminders;
  final bool droppedLastCallAsSuperseded;
}

/// Deterministic planner generating the 3-stage task ladder, 8 PM Night Check,
/// and Last-Call alerts while strictly respecting Quiet Hours.
abstract final class ReminderScheduler {
  static const int nightCheckNotificationId = 900001;
  static const int lastCallNotificationId = 900002;

  /// Stable 31-bit FNV-1a notification ID deterministic across Dart VM restarts.
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    // Keep strictly inside [100, 899999] range away from reserved digest IDs.
    return 100 + (hash & 0x000FFFFF) % 890000;
  }

  static ReminderPlan buildPlan({
    required List<Task> activeTasks,
    required UserSettings settings,
    required DateTime nowLocal,
    bool leetcodeCompletedToday = false,
    bool githubCompletedToday = false,
  }) {
    final onlyActive =
        activeTasks.where((t) => t.status == TaskStatus.active).toList();
    if (onlyActive.isEmpty) {
      return const ReminderPlan(
        reminders: [],
        droppedLastCallAsSuperseded: false,
      );
    }

    final reminders = <ScheduledReminder>[];

    // 1. Per-task Stage 1 (T-0 Due) & Stage 2 (T+30m Nudge)
    for (final task in onlyActive) {
      final dueLocal = task.dueAtUtc.toLocal();
      final canSnooze = task.snoozeCount < 3 && !task.isSnoozeLocked;
      final isLocked = task.snoozeCount >= 3 || task.isSnoozeLocked;

      final dueAdj = QuietHoursCalculator.deferForSettings(dueLocal, settings);
      DateTime? scheduledDueTime;
      if (dueAdj.fireAtLocal.isAfter(nowLocal)) {
        scheduledDueTime = dueAdj.fireAtLocal;
        reminders.add(
          ScheduledReminder(
            notificationId: stableId('${task.id}:due'),
            kind: ReminderKind.due,
            fireAtLocal: scheduledDueTime,
            title: 'Time for: ${task.title}',
            body:
                'Est. ${DateFormatters.formatDurationMinutes(task.estimatedMinutes)} · Lock in and ship it.',
            taskId: task.id,
            allowSnoozeAction: canSnooze,
            isLockedUnlockPrompt: isLocked,
            wasDeferredFromQuietHours: dueAdj.wasDeferred,
          ),
        );
      }

      final nudgeRaw = dueLocal.add(const Duration(minutes: 30));
      final nudgeAdj =
          QuietHoursCalculator.deferForSettings(nudgeRaw, settings);
      final collidesWithDue = scheduledDueTime != null &&
          _isSameMinute(scheduledDueTime, nudgeAdj.fireAtLocal);

      if (nudgeAdj.fireAtLocal.isAfter(nowLocal) && !collidesWithDue) {
        reminders.add(
          ScheduledReminder(
            notificationId: stableId('${task.id}:nudge'),
            kind: ReminderKind.followUpNudge,
            fireAtLocal: nudgeAdj.fireAtLocal,
            title: 'Still open: ${task.title}',
            body:
                'Takes ~${DateFormatters.formatDurationMinutes(task.estimatedMinutes)}. Knock it out now.',
            taskId: task.id,
            allowSnoozeAction: canSnooze,
            isLockedUnlockPrompt: isLocked,
            wasDeferredFromQuietHours: nudgeAdj.wasDeferred,
          ),
        );
      }
    }

    // Identify tasks due today (or already overdue today) for Night Check & Last Call.
    final endOfToday =
        DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 23, 59, 59);
    final openTonight = onlyActive
        .where((t) => !t.dueAtUtc.toLocal().isAfter(endOfToday))
        .toList()
      ..sort((a, b) => a.dueAtUtc.compareTo(b.dueAtUtc));

    // 2. 8:00 PM Night Check Digest (skipped automatically if 0 open tasks).
    DateTime? nightCheckTime;
    if (settings.nightCheckEnabled && openTonight.isNotEmpty) {
      final candidate = _todayAtMinutes(
        nowLocal,
        settings.nightCheckMinutesFromMidnight,
      );
      final isQuiet = QuietHoursCalculator.isInsideQuietHours(
        candidate,
        sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
        sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
      );

      if (!isQuiet && candidate.isAfter(nowLocal)) {
        nightCheckTime = candidate;
        reminders.add(
          ScheduledReminder(
            notificationId: nightCheckNotificationId,
            kind: ReminderKind.nightCheckDigest,
            fireAtLocal: candidate,
            title: _buildNightCheckTitle(openTonight.length),
            body: _buildNightCheckBody(
              openTonight,
              leetcodeCompletedToday: leetcodeCompletedToday,
              githubCompletedToday: githubCompletedToday,
            ),
            taskId: openTonight.length == 1 ? openTonight.first.id : null,
            allowSnoozeAction: false,
          ),
        );
      }
    }

    // 3. Stage 3: Last-Call Alert (configurable daily time, default 10:30 PM).
    var droppedLastCall = false;
    if (openTonight.isNotEmpty) {
      final lastCallCandidate = _todayAtMinutes(
        nowLocal,
        settings.lastCallMinutesFromMidnight,
      );
      final isLastCallInQuiet = QuietHoursCalculator.isInsideQuietHours(
        lastCallCandidate,
        sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
        sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
      );

      if (isLastCallInQuiet) {
        // Superseded by Night Check or dropped instead of firing at wake+15m next day.
        droppedLastCall = true;
      } else if (lastCallCandidate.isAfter(nowLocal)) {
        final collidesWithNightCheck = nightCheckTime != null &&
            _isSameMinute(nightCheckTime, lastCallCandidate);
        if (!collidesWithNightCheck) {
          final top = openTonight.first;
          final single = openTonight.length == 1;
          reminders.add(
            ScheduledReminder(
              notificationId: lastCallNotificationId,
              kind: ReminderKind.lastCall,
              fireAtLocal: lastCallCandidate,
              title: single
                  ? 'Last call: ${top.title}'
                  : 'Last call: ${openTonight.length} tasks still open',
              body: single
                  ? 'Before sleep hits — ~${DateFormatters.formatDurationMinutes(top.estimatedMinutes)} left.'
                  : '${top.title} + ${openTonight.length - 1} more before sleep.',
              taskId: single ? top.id : null,
              allowSnoozeAction: single &&
                  top.snoozeCount < 3 &&
                  !top.isSnoozeLocked,
              isLockedUnlockPrompt:
                  single && (top.snoozeCount >= 3 || top.isSnoozeLocked),
            ),
          );
        }
      }
    }

    reminders.sort((a, b) => a.fireAtLocal.compareTo(b.fireAtLocal));
    return ReminderPlan(
      reminders: reminders,
      droppedLastCallAsSuperseded: droppedLastCall,
    );
  }

  static String _buildNightCheckTitle(int count) {
    if (count == 1) return '1 thing still open tonight';
    return '$count things still open before midnight';
  }

  static String _buildNightCheckBody(
    List<Task> openTonight, {
    required bool leetcodeCompletedToday,
    required bool githubCompletedToday,
  }) {
    if (openTonight.length == 3 &&
        openTonight.every((t) => t.kind == TaskKind.general)) {
      return CopyBank.nightCheck;
    }

    final labels = openTonight.take(3).map((t) {
      if (t.kind == TaskKind.leetcode && !leetcodeCompletedToday) {
        return '${t.title} (streak at risk!)';
      }
      if (t.kind == TaskKind.gitProject && !githubCompletedToday) {
        return '${t.title} (streak at risk!)';
      }
      return t.title;
    }).toList();

    final suffix = openTonight.length > 3
        ? ' +${openTonight.length - 3} more'
        : '';
    return '${openTonight.length} left tonight: ${labels.join(', ')}$suffix';
  }

  static DateTime _todayAtMinutes(DateTime nowLocal, int minutesFromMidnight) {
    final clamped = ((minutesFromMidnight % 1440) + 1440) % 1440;
    return DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      clamped ~/ 60,
      clamped % 60,
    );
  }

  static bool _isSameMinute(DateTime a, DateTime b) {
    return a.year == b.year &&
        a.month == b.month &&
        a.day == b.day &&
        a.hour == b.hour &&
        a.minute == b.minute;
  }
}
