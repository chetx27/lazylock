import 'dart:math' as math;

import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/date_formatters.dart';

class RankedTask {
  const RankedTask({
    required this.task,
    required this.score,
    required this.isOverdue,
    required this.isStreakAtRisk,
    required this.isActiveFocus,
  });

  final Task task;
  final double score;
  final bool isOverdue;
  final bool isStreakAtRisk;
  final bool isActiveFocus;
}

class HomeTaskBuckets {
  const HomeTaskBuckets({
    required this.nowTask,
    required this.laterToday,
    required this.upcoming,
    required this.overdue,
  });

  final RankedTask? nowTask;
  final List<RankedTask> laterToday;
  final List<RankedTask> upcoming;
  final List<RankedTask> overdue;

  bool get isEmpty =>
      nowTask == null &&
      laterToday.isEmpty &&
      upcoming.isEmpty &&
      overdue.isEmpty;
}

