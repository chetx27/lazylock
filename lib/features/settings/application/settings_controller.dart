import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';

final userSettingsStreamProvider = StreamProvider<UserSettings>((ref) {
  return ref.watch(appDatabaseProvider).watchUserSettings();
});

final settingsControllerProvider =
    NotifierProvider<SettingsController, void>(SettingsController.new);

class SettingsController extends Notifier<void> {
  @override
  void build() {}

  AppDatabase get _db => ref.read(appDatabaseProvider);

  Future<void> updateSleepWindow({
    required int startMinutesFromMidnight,
    required int endMinutesFromMidnight,
  }) async {
    await _db.updateUserSettings(
      UserSettingsTableCompanion(
        sleepStartMinutesFromMidnight: Value(startMinutesFromMidnight),
        sleepEndMinutesFromMidnight: Value(endMinutesFromMidnight),
      ),
    );
    unawaited(LazyHaptics.chipLockedIn());
    await ref.read(tasksControllerProvider.notifier).syncReminders();
  }

  Future<void> updateLastCallMinutes(int minutesFromMidnight) async {
    await _db.updateUserSettings(
      UserSettingsTableCompanion(
        lastCallMinutesFromMidnight: Value(minutesFromMidnight),
      ),
    );
    unawaited(LazyHaptics.chipLockedIn());
    await ref.read(tasksControllerProvider.notifier).syncReminders();
  }

  Future<void> updateNightCheck({
    bool? enabled,
    int? minutesFromMidnight,
  }) async {
    await _db.updateUserSettings(
      UserSettingsTableCompanion(
        nightCheckEnabled:
            enabled != null ? Value(enabled) : const Value.absent(),
        nightCheckMinutesFromMidnight: minutesFromMidnight != null
            ? Value(minutesFromMidnight)
            : const Value.absent(),
      ),
    );
    unawaited(LazyHaptics.chipLockedIn());
    await ref.read(tasksControllerProvider.notifier).syncReminders();
  }
}
