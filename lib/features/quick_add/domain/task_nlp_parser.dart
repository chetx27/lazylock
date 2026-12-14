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

  static final RegExp _time12hRegex = RegExp(
    r'(?:\b(?:at|by|before)\s+)?\b(1[0-2]|0?[1-9])(?::([0-5]\d))?\s*(am|pm)\b',
    caseSensitive: false,
  );

  static final RegExp _time24hRegex = RegExp(
    r'(?:\b(?:at|by|before)\s+)?\b([01]?\d|2[0-3]):([0-5]\d)\b',
    caseSensitive: false,
  );

  static final RegExp _trailingDanglingPrep = RegExp(
    r'(?:\s+|\b)(at|on|by|for|due|before|until)\s*$',
    caseSensitive: false,
  );

  static final RegExp _leadingDanglingPrep = RegExp(
    r'^(at|on|by|for|due|before|until)\b\s*',
    caseSensitive: false,
  );

  /// Computes the default "tonight" DateTime for the given local clock.
  /// - 9:00 PM today if before 9:00 PM
  /// - `now + 1h` capped at 11:30 PM if between 9:00 PM and 11:30 PM
  /// - `now + 30m` if already past 11:30 PM so it never lands in the past
  static DateTime computeTonightTarget(DateTime nowLocal) {
    final ninePm = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 21, 0);
    if (nowLocal.isBefore(ninePm)) {
      return ninePm;
    }
    final cap = DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 23, 30);
    if (nowLocal.isBefore(cap)) {
      final plusOneHour = nowLocal.add(const Duration(hours: 1));
      return plusOneHour.isAfter(cap) ? cap : plusOneHour;
    }
    return nowLocal.add(const Duration(minutes: 30));
  }

  /// Computes tomorrow at 9:00 AM in local time.
  static DateTime computeTomorrowTarget(DateTime nowLocal) {
    return DateTime(nowLocal.year, nowLocal.month, nowLocal.day + 1, 9, 0);
  }

  static ParsedTaskDraft parse(
    String rawInput, {
    required DateTime nowLocal,
    int defaultEstimatedMinutes = 30,
  }) {
    final trimmedRaw = rawInput.trim();
    if (trimmedRaw.isEmpty) {
      return ParsedTaskDraft(
        rawInput: rawInput,
        cleanTitle: '',
        dueAtLocal: null,
        hasExplicitTime: false,
        timeChipLabel: null,
        rolledToTomorrow: false,
        recurrenceRule: null,
        recurrenceLabel: null,
        estimatedMinutes: defaultEstimatedMinutes,
        hasExplicitDuration: false,
        kind: TaskKind.general,
      );
    }

    // 1. Invisible category detection (non-destructive).
    final kind = _detectKind(trimmedRaw);

    var working = trimmedRaw;

    // 2. Relative offset ("in 2h", "in 45m").
    Duration? relativeOffset;
    final relativeMatch = _relativeRegex.firstMatch(working);
    if (relativeMatch != null) {
      final mins = _parseAmountToMinutes(
        relativeMatch.group(1)!,
        relativeMatch.group(2)!,
      );
      if (mins != null) {
        relativeOffset = Duration(minutes: mins);
        working = _removeSpan(working, relativeMatch.start, relativeMatch.end);
      }
    }

    // 3. Duration hint ("30m", "1.5h", "2 hrs").
    var estimatedMinutes = defaultEstimatedMinutes;
    var hasExplicitDuration = false;
    final durationMatch = _durationRegex.firstMatch(working);
    if (durationMatch != null) {
      final mins = _parseAmountToMinutes(
        durationMatch.group(1)!,
        durationMatch.group(2)!,
      );
      if (mins != null) {
        estimatedMinutes = mins.clamp(5, 720);
        hasExplicitDuration = true;
        working = _removeSpan(working, durationMatch.start, durationMatch.end);
      }
    }

    // 4. Recurrence rules ("daily", "weekdays", "every mon").
    String? recurrenceRule;
    String? recurrenceLabel;
    int? recurringWeekday;

    final everyWeekdayMatch = _everyWeekdayRegex.firstMatch(working);
    if (everyWeekdayMatch != null) {
      final weekdayNum = _weekdayFromToken(everyWeekdayMatch.group(1)!);
      final shortKey = _weekdayShortKey(weekdayNum);
      final displayDay = _weekdayDisplay(weekdayNum);
      recurrenceRule = 'weekly:$shortKey';
      recurrenceLabel = 'Every $displayDay';
      recurringWeekday = weekdayNum;
      working = _removeSpan(
        working,
        everyWeekdayMatch.start,
        everyWeekdayMatch.end,
      );
    } else {
      final dailyMatch = _dailyRegex.firstMatch(working);
      if (dailyMatch != null) {
        recurrenceRule = 'daily';
        recurrenceLabel = 'Daily';
        working = _removeSpan(working, dailyMatch.start, dailyMatch.end);
      } else {
        final weekdaysMatch = _weekdaysRegex.firstMatch(working);
        if (weekdaysMatch != null) {
          recurrenceRule = 'weekdays';
          recurrenceLabel = 'Weekdays';
          working = _removeSpan(
            working,
            weekdaysMatch.start,
            weekdaysMatch.end,
          );
        }
      }
    }

    // 5. Date anchors ("tonight", "tomorrow", "today", weekday).
    var isTonight = false;
    var isToday = false;
    var isTomorrow = false;
    int? targetWeekday = recurringWeekday;

    final tonightMatch = _tonightRegex.firstMatch(working);
    if (tonightMatch != null) {
      isTonight = true;
      working = _removeSpan(working, tonightMatch.start, tonightMatch.end);
    }

    final tomorrowMatch = _tomorrowRegex.firstMatch(working);
    if (tomorrowMatch != null && !isTonight) {
      isTomorrow = true;
      working = _removeSpan(working, tomorrowMatch.start, tomorrowMatch.end);
    }

    final todayMatch = _todayRegex.firstMatch(working);
    if (todayMatch != null && !isTonight && !isTomorrow) {
      isToday = true;
      working = _removeSpan(working, todayMatch.start, todayMatch.end);
    }

    if (!isTonight && !isTomorrow && !isToday) {
      final weekdayMatch = _weekdayRegex.firstMatch(working);
      if (weekdayMatch != null) {
        targetWeekday = _weekdayFromToken(weekdayMatch.group(1)!);
        working = _removeSpan(working, weekdayMatch.start, weekdayMatch.end);
      }
    }

    // 6. Explicit clock time ("midnight", "noon", "5pm", "5:30 pm", "17:00").
    ({int hour, int minute})? explicitTime;

    final namedMatch = _namedTimeRegex.firstMatch(working);
    if (namedMatch != null) {
      final token = namedMatch.group(1)!.toLowerCase();
      explicitTime = token == 'midnight'
          ? (hour: 23, minute: 59)
          : (hour: 12, minute: 0);
      working = _removeSpan(working, namedMatch.start, namedMatch.end);
    } else {
      final m12 = _time12hRegex.firstMatch(working);
      if (m12 != null) {
        final rawHour = int.parse(m12.group(1)!);
        final minute = m12.group(2) != null ? int.parse(m12.group(2)!) : 0;
        final period = m12.group(3)!.toLowerCase();
        var hour24 = rawHour % 12;
        if (period == 'pm') hour24 += 12;
        explicitTime = (hour: hour24, minute: minute);
        working = _removeSpan(working, m12.start, m12.end);
      } else {
        final m24 = _time24hRegex.firstMatch(working);
        if (m24 != null) {
          final hour = int.parse(m24.group(1)!);
          final minute = int.parse(m24.group(2)!);
          explicitTime = (hour: hour, minute: minute);
          working = _removeSpan(working, m24.start, m24.end);
        }
      }
    }

    // 7. Resolve final dueAtLocal.
    DateTime? dueAtLocal;
    var rolledToTomorrow = false;
    String? timeChipLabel;

    if (relativeOffset != null) {
      dueAtLocal = nowLocal.add(relativeOffset);
      timeChipLabel = _formatRelativeChip(relativeOffset, dueAtLocal);
    } else if (isTonight) {
      if (explicitTime != null) {
        final candidate = DateTime(
          nowLocal.year,
          nowLocal.month,
          nowLocal.day,
          explicitTime.hour,
          explicitTime.minute,
        );
        dueAtLocal = candidate.isAfter(nowLocal)
            ? candidate
            : computeTonightTarget(nowLocal);
      } else {
        dueAtLocal = computeTonightTarget(nowLocal);
      }
      timeChipLabel = 'Tonight, ${DateFormatters.formatTime12h(dueAtLocal)}';
    } else if (isTomorrow) {
      final hour = explicitTime?.hour ?? 9;
      final minute = explicitTime?.minute ?? 0;
      dueAtLocal = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day + 1,
        hour,
        minute,
      );
      timeChipLabel = 'Tomorrow, ${DateFormatters.formatTime12h(dueAtLocal)}';
    } else if (targetWeekday != null) {
      final hour = explicitTime?.hour ?? 9;
      final minute = explicitTime?.minute ?? 0;
      final daysAhead = (targetWeekday - nowLocal.weekday + 7) % 7;
      var candidate = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day + daysAhead,
        hour,
        minute,
      );
      if (!candidate.isAfter(nowLocal)) {
        candidate = candidate.add(const Duration(days: 7));
      }
      dueAtLocal = candidate;
      timeChipLabel = DateFormatters.formatDayAndTime(dueAtLocal, nowLocal);
    } else if (isToday) {
      if (explicitTime != null) {
        final candidate = DateTime(
          nowLocal.year,
          nowLocal.month,
          nowLocal.day,
          explicitTime.hour,
          explicitTime.minute,
        );
        if (!candidate.isAfter(nowLocal)) {
          dueAtLocal = candidate.add(const Duration(days: 1));
          rolledToTomorrow = true;
        } else {
          dueAtLocal = candidate;
        }
      } else {
        dueAtLocal = computeTonightTarget(nowLocal);
      }
      timeChipLabel = DateFormatters.formatDayAndTime(dueAtLocal, nowLocal);
    } else if (explicitTime != null) {
      var candidate = DateTime(
        nowLocal.year,
        nowLocal.month,
        nowLocal.day,
        explicitTime.hour,
        explicitTime.minute,
      );
      if (!candidate.isAfter(nowLocal)) {
        candidate = candidate.add(const Duration(days: 1));
        rolledToTomorrow = true;
      }
      dueAtLocal = candidate;
      timeChipLabel = DateFormatters.formatDayAndTime(dueAtLocal, nowLocal);
    }

    // 8. Clean up dangling prepositions/punctuation from title.
    final cleanTitle = _cleanRemainingTitle(working, fallback: trimmedRaw);

    return ParsedTaskDraft(
      rawInput: rawInput,
      cleanTitle: cleanTitle,
      dueAtLocal: dueAtLocal,
      hasExplicitTime: dueAtLocal != null,
      timeChipLabel: timeChipLabel,
      rolledToTomorrow: rolledToTomorrow,
      recurrenceRule: recurrenceRule,
      recurrenceLabel: recurrenceLabel,
      estimatedMinutes: estimatedMinutes,
      hasExplicitDuration: hasExplicitDuration,
      kind: kind,
    );
  }

  static TaskKind _detectKind(String input) {
    if (_leetcodeRegex.hasMatch(input)) {
      return TaskKind.leetcode;
    }
    if (_gitRegex.hasMatch(input)) {
      return TaskKind.gitProject;
    }
    return TaskKind.general;
  }

  static int? _parseAmountToMinutes(String numToken, String unitToken) {
    final amount = double.tryParse(numToken);
    if (amount == null || amount <= 0) return null;
    final lowerUnit = unitToken.toLowerCase();
    if (lowerUnit.startsWith('h')) {
      return (amount * 60).round();
    }
    return amount.round();
  }

  static String _removeSpan(String source, int start, int end) {
    final before = source.substring(0, start);
    final after = source.substring(end);
    return '$before $after';
  }

  static String _cleanRemainingTitle(
    String input, {
    required String fallback,
  }) {
    var cleaned = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'^[,:\-\s]+|[,:\-\s]+$'), '').trim();

    String previous;
    do {
      previous = cleaned;
      cleaned = cleaned.replaceFirst(_trailingDanglingPrep, '').trim();
      cleaned = cleaned.replaceFirst(_leadingDanglingPrep, '').trim();
      cleaned = cleaned.replaceAll(RegExp(r'^[,:\-\s]+|[,:\-\s]+$'), '').trim();
    } while (cleaned != previous && cleaned.isNotEmpty);

    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _formatRelativeChip(Duration offset, DateTime targetLocal) {
    final mins = offset.inMinutes;
    if (mins < 60) {
      return 'In ${mins}m · ${DateFormatters.formatTime12h(targetLocal)}';
    }
    final hrs = mins ~/ 60;
    final rem = mins % 60;
    final durStr = rem == 0 ? '${hrs}h' : '${hrs}h ${rem}m';
    return 'In $durStr · ${DateFormatters.formatTime12h(targetLocal)}';
  }

  static int _weekdayFromToken(String token) {
    switch (token.toLowerCase()) {
      case 'mon':
      case 'monday':
        return DateTime.monday;
      case 'tue':
      case 'tues':
      case 'tuesday':
        return DateTime.tuesday;
      case 'wed':
      case 'wednesday':
        return DateTime.wednesday;
      case 'thu':
      case 'thurs':
      case 'thursday':
        return DateTime.thursday;
      case 'fri':
      case 'friday':
        return DateTime.friday;
      case 'sat':
      case 'saturday':
        return DateTime.saturday;
      case 'sun':
      case 'sunday':
        return DateTime.sunday;
      default:
        return DateTime.monday;
    }
  }

  static String _weekdayShortKey(int weekday) {
    const keys = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
    return keys[weekday - 1];
  }

  static String _weekdayDisplay(int weekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[weekday - 1];
  }
}
