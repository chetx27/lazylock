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

