import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/core/services/reminder_scheduler.dart';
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

