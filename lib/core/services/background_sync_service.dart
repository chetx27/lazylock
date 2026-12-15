import 'package:flutter/widgets.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/services/notification_service.dart';
import 'package:workmanager/workmanager.dart';

const String kPeriodicReminderSyncTask = 'lazylock_periodic_reminder_sync';

@pragma('vm:entry-point')
void backgroundSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final db = AppDatabase.open();
    try {
      await NotificationService.instance.ensureTimezonesConfigured();
      await NotificationService.instance.syncFromDatabase(db);
      return true;
    } catch (_) {
      return false;
    } finally {
      await db.close();
    }
  });
}

/// Registers periodic WorkManager recovery so reminders survive Doze,
/// package updates, and timezone changes even if the app stays closed.
abstract final class BackgroundSyncService {
  static Future<void> initialize() async {
    await Workmanager().initialize(backgroundSyncCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      kPeriodicReminderSyncTask,
      kPeriodicReminderSyncTask,
      frequency: const Duration(hours: 4),
    );
  }
}
