import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/clock_service.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';
import 'package:uuid/uuid.dart';

final clockServiceProvider = Provider<ClockService>(
  (ref) => const SystemClockService(),
);

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final activeTasksStreamProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(appDatabaseProvider).watchActiveTasks();
});

final clockTickProvider = StreamProvider<DateTime>((ref) {
  final clock = ref.watch(clockServiceProvider);
  return Stream<DateTime>.periodic(
    const Duration(seconds: 30),
    (_) => clock.nowUtc(),
  );
});

final promotedTaskIdProvider = StateProvider<String?>((ref) => null);

final homeBucketsProvider = Provider<AsyncValue<HomeTaskBuckets>>((ref) {
  final tasksAsync = ref.watch(activeTasksStreamProvider);
  // Subscribe to periodic ticks so countdown pills & overdue buckets stay live.
  final tickUtc =
      ref.watch(clockTickProvider).valueOrNull ??
      ref.read(clockServiceProvider).nowUtc();
  final promotedId = ref.watch(promotedTaskIdProvider);

  return tasksAsync.whenData(
    (tasks) => NowRanker.rankAndBucket(
      activeTasks: tasks,
      nowUtc: tickUtc,
      promotedTaskId: promotedId,
    ),
  );
});

final lockVisualStateProvider =
    NotifierProvider<LockVisualStateNotifier, LockVisualState>(
  LockVisualStateNotifier.new,
);

class LockVisualStateNotifier extends Notifier<LockVisualState> {
  Timer? _resetTimer;

