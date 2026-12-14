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

/// Deterministic scoring and bucketing engine for the single-screen Home view.
abstract final class NowRanker {
  static HomeTaskBuckets rankAndBucket({
    required List<Task> activeTasks,
    required DateTime nowUtc,
    String? activeFocusTaskId,
    String? promotedTaskId,
    bool leetcodeCompletedToday = false,
    bool githubCompletedToday = false,
  }) {
    final onlyActive =
        activeTasks.where((t) => t.status == TaskStatus.active).toList();
    if (onlyActive.isEmpty) {
      return const HomeTaskBuckets(
        nowTask: null,
        laterToday: [],
        upcoming: [],
        overdue: [],
      );
    }

    final nowLocal = nowUtc.toLocal();

    final ranked = onlyActive.map((task) {
      return _scoreTask(
        task: task,
        nowUtc: nowUtc,
        nowLocal: nowLocal,
        activeFocusTaskId: activeFocusTaskId,
        promotedTaskId: promotedTaskId,
        leetcodeCompletedToday: leetcodeCompletedToday,
        githubCompletedToday: githubCompletedToday,
      );
    }).toList();

    ranked.sort((a, b) {
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) return scoreCmp;
      final dueCmp = a.task.dueAtUtc.compareTo(b.task.dueAtUtc);
      if (dueCmp != 0) return dueCmp;
      return a.task.createdAtUtc.compareTo(b.task.createdAtUtc);
    });

    final nowTask = ranked.first;
    final rest = ranked.sublist(1);

    final laterToday = <RankedTask>[];
    final upcoming = <RankedTask>[];
    final overdue = <RankedTask>[];

    for (final item in rest) {
      if (item.isOverdue) {
        overdue.add(item);
      } else if (DateFormatters.isSameCalendarDay(
        item.task.dueAtUtc.toLocal(),
        nowLocal,
      )) {
        laterToday.add(item);
      } else {
        upcoming.add(item);
      }
    }

    laterToday.sort((a, b) => a.task.dueAtUtc.compareTo(b.task.dueAtUtc));
    upcoming.sort((a, b) => a.task.dueAtUtc.compareTo(b.task.dueAtUtc));
    overdue.sort((a, b) => a.task.dueAtUtc.compareTo(b.task.dueAtUtc));

    return HomeTaskBuckets(
      nowTask: nowTask,
      laterToday: laterToday,
      upcoming: upcoming,
      overdue: overdue,
    );
  }

  static RankedTask _scoreTask({
    required Task task,
    required DateTime nowUtc,
    required DateTime nowLocal,
    required String? activeFocusTaskId,
    required String? promotedTaskId,
    required bool leetcodeCompletedToday,
    required bool githubCompletedToday,
  }) {
    var score = 0.0;
    final dueUtc = task.dueAtUtc.toUtc();
    final isActiveFocus = activeFocusTaskId != null && task.id == activeFocusTaskId;
    final isPromoted = promotedTaskId != null && task.id == promotedTaskId;
    final isOverdue = dueUtc.isBefore(nowUtc);

    if (isActiveFocus) {
      score += 10000.0;
    } else if (isPromoted) {
      score += 1000.0;
    }

    final isStreakAtRisk = _isStreakAtRisk(
      kind: task.kind,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
      leetcodeCompletedToday: leetcodeCompletedToday,
      githubCompletedToday: githubCompletedToday,
    );

    if (isStreakAtRisk) {
      score += 500.0;
    }

    if (isOverdue) {
      final hoursOverdue = nowUtc.difference(dueUtc).inMinutes / 60.0;
      score += 300.0 + math.min(hoursOverdue * 10.0, 200.0);
    } else {
      final minutesUntilDue = dueUtc.difference(nowUtc).inMinutes.toDouble();
      if (minutesUntilDue <= 180.0) {
        score += 250.0 - minutesUntilDue;
      } else if (DateFormatters.isSameCalendarDay(dueUtc.toLocal(), nowLocal)) {
        score += 40.0 - (minutesUntilDue / 1440.0);
      } else {
        score += -(minutesUntilDue / 1440.0);
      }
    }

    return RankedTask(
      task: task,
      score: score,
      isOverdue: isOverdue,
      isStreakAtRisk: isStreakAtRisk,
      isActiveFocus: isActiveFocus,
    );
  }

  static bool _isStreakAtRisk({
    required TaskKind kind,
    required DateTime nowUtc,
    required DateTime nowLocal,
    required bool leetcodeCompletedToday,
    required bool githubCompletedToday,
  }) {
    if (kind == TaskKind.leetcode && !leetcodeCompletedToday) {
      final nextUtcMidnight = DateTime.utc(
        nowUtc.year,
        nowUtc.month,
        nowUtc.day + 1,
      );
      return nextUtcMidnight.difference(nowUtc) <= const Duration(hours: 4);
    }
    if (kind == TaskKind.gitProject && !githubCompletedToday) {
      final nextLocalMidnight = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day + 1,
      );
      return nextLocalMidnight.difference(nowLocal) <= const Duration(hours: 4);
    }
    return false;
  }
}
