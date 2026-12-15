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

