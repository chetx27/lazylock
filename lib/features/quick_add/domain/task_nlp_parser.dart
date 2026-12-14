import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/date_formatters.dart';

/// Parsed structured task intent generated deterministically on-device.
class ParsedTaskDraft {
  const ParsedTaskDraft({
    required this.rawInput,
    required this.cleanTitle,
    required this.dueAtLocal,
    required this.hasExplicitTime,
    required this.timeChipLabel,
    required this.rolledToTomorrow,
    required this.recurrenceRule,
    required this.recurrenceLabel,
    required this.estimatedMinutes,
    required this.hasExplicitDuration,
    required this.kind,
  });

  final String rawInput;
  final String cleanTitle;
  final DateTime? dueAtLocal;
  final bool hasExplicitTime;
  final String? timeChipLabel;
  final bool rolledToTomorrow;
  final String? recurrenceRule;
  final String? recurrenceLabel;
  final int estimatedMinutes;
  final bool hasExplicitDuration;
  final TaskKind kind;
}

/// Pure Dart, zero-LLM natural-language task parser.
abstract final class TaskNlpParser {
  static final RegExp _leetcodeRegex = RegExp(
    r'\b(leetcode|lc|dsa)\b',
    caseSensitive: false,
  );
  static final RegExp _gitRegex = RegExp(
    r'\b(git|github|commit|push|repo|pr|pull\s+request|project)\b',
    caseSensitive: false,
  );

  static final RegExp _relativeRegex = RegExp(
    r'\bin\s+(\d+(?:\.\d+)?)\s*(hrs?|hours?|mins?|minutes?|h|m)\b',
    caseSensitive: false,
  );

  static final RegExp _durationRegex = RegExp(
    r'(?:^|\s)(?:for\s+)?(\d+(?:\.\d+)?)\s*(hrs?|hours?|mins?|minutes?|h|m)\b',
    caseSensitive: false,
  );

  static final RegExp _dailyRegex = RegExp(
    r'\b(every\s+day|everyday|daily)\b',
    caseSensitive: false,
  );

  static final RegExp _weekdaysRegex = RegExp(
    r'\b(every\s+weekday|weekdays)\b',
    caseSensitive: false,
  );

  static final RegExp _everyWeekdayRegex = RegExp(
    r'\bevery\s+(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thu|friday|fri|saturday|sat|sunday|sun)\b',
    caseSensitive: false,
  );

  static final RegExp _tonightRegex = RegExp(
    r'(?:\b(?:for|by|at|on|before|due)\s+)?\btonight\b',
    caseSensitive: false,
  );

  static final RegExp _todayRegex = RegExp(
    r'(?:\b(?:for|by|at|on|before|due)\s+)?\btoday\b',
    caseSensitive: false,
  );

  static final RegExp _tomorrowRegex = RegExp(
    r'(?:\b(?:for|by|at|on|before|due)\s+)?\b(tomorrow|tmrw|tmw)\b',
    caseSensitive: false,
  );

  static final RegExp _weekdayRegex = RegExp(
    r'(?:\b(?:on|by|before|due)\s+)?(?:\bnext\s+)?\b(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thu|friday|fri|saturday|sat|sunday|sun)\b',
    caseSensitive: false,
  );

  static final RegExp _namedTimeRegex = RegExp(
    r'(?:\b(?:at|by|before|until)\s+)?\b(midnight|noon)\b',
    caseSensitive: false,
  );

