import 'package:drift/drift.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/notification_service.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/features/streaks/data/github_client.dart';
import 'package:lazylock/features/streaks/data/leetcode_client.dart';
import 'package:lazylock/features/streaks/data/streak_check_result.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';
import 'package:workmanager/workmanager.dart';

const String kPeriodicReminderSyncTask = 'lazylock_periodic_reminder_sync';
const String kPeriodicStreakSyncTask = 'lazylock_periodic_streak_sync';

@pragma('vm:entry-point')
void backgroundSyncCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final db = AppDatabase.open();
    try {
      await NotificationService.instance.ensureTimezonesConfigured();
      if (taskName == kPeriodicStreakSyncTask) {
        await _runBackgroundStreakSync(db);
      }
      await NotificationService.instance.syncFromDatabase(db);
      return true;
    } catch (_) {
      return false;
    } finally {
      await db.close();
    }
  });
}

Future<void> _runBackgroundStreakSync(AppDatabase db) async {
  final settings = await db.getUserSettings();
  final nowLocal = DateTime.now();
  final nowUtc = nowLocal.toUtc();

  // Only poll public streak APIs during waking hours to save battery.
  if (QuietHoursCalculator.isInsideQuietHours(
    nowLocal,
    sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
    sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
  )) {
    return;
  }

  final endOfTodayUtc =
      DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 23, 59, 59)
          .toUtc();
  final httpClient = http.Client();
  try {
    final lcUser = StreakResetCalculator.normalizeUsername(
      settings.leetcodeUsername,
    );
    if (lcUser != null) {
      final result = await LeetCodeClient(httpClient: httpClient).checkTodayAc(
        username: lcUser,
        nowUtc: nowUtc,
      );
      if (result is StreakCheckSuccess) {
        await db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.leetcode),
            username: Value(lcUser),
            isCompletedToday: Value(result.isCompletedToday),
            lastVerifiedAtUtc: Value(nowUtc),
            lastError: const Value(null),
            lastSubmissionSummary: Value(result.summary),
          ),
        );
        if (result.isCompletedToday) {
          await db.completeActiveTasksByKind(
            kind: TaskKind.leetcode,
            completedAtUtc: nowUtc,
            endOfTodayUtc: endOfTodayUtc,
          );
        }
      }
    }

    final ghUser = StreakResetCalculator.normalizeUsername(
      settings.githubUsername,
    );
    if (ghUser != null) {
      final existing = await db.getStreakCache(StreakProvider.github);
      final sameDay = existing != null &&
          existing.username == ghUser &&
          StreakResetCalculator.isVerifiedWithinCurrentDay(
            provider: StreakProvider.github,
            lastVerifiedAtUtc: existing.lastVerifiedAtUtc,
            nowUtc: nowUtc,
            nowLocal: nowLocal,
          );
      final result = await GitHubClient(httpClient: httpClient).checkTodayPush(
        username: ghUser,
        nowLocal: nowLocal,
        previousEtag: sameDay ? existing.lastEtag : null,
      );
      if (result is StreakCheckSuccess) {
        await db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.github),
            username: Value(ghUser),
            isCompletedToday: Value(result.isCompletedToday),
            lastVerifiedAtUtc: Value(nowUtc),
            lastEtag: Value(result.etag),
            lastError: const Value(null),
            lastSubmissionSummary: Value(result.summary),
          ),
        );
        if (result.isCompletedToday) {
          await db.completeActiveTasksByKind(
            kind: TaskKind.gitProject,
            completedAtUtc: nowUtc,
            endOfTodayUtc: endOfTodayUtc,
          );
        }
      } else if (result is StreakCheckNotModified) {
        await db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.github),
            username: Value(ghUser),
            isCompletedToday: Value(existing?.isCompletedToday ?? false),
            lastVerifiedAtUtc: Value(nowUtc),
            lastEtag: Value(result.etag ?? existing?.lastEtag),
            lastError: const Value(null),
            lastSubmissionSummary: Value(existing?.lastSubmissionSummary),
          ),
        );
      }
    }
  } finally {
    httpClient.close();
  }
}

/// Registers periodic WorkManager recovery so reminders survive Doze,
/// package updates, and timezone changes, plus 2-hour waking-hours streak sync.
abstract final class BackgroundSyncService {
  static Future<void> initialize() async {
    await Workmanager().initialize(backgroundSyncCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      kPeriodicReminderSyncTask,
      kPeriodicReminderSyncTask,
      frequency: const Duration(hours: 4),
    );
    await Workmanager().registerPeriodicTask(
      kPeriodicStreakSyncTask,
      kPeriodicStreakSyncTask,
      frequency: const Duration(hours: 2),
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}
