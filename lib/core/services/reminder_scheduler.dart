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

