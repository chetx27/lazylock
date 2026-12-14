import 'package:drift/drift.dart';

/// Invisible auto-detected task category used for streak & context workflows.
enum TaskKind {
  general,
  leetcode,
  gitProject,
}

/// Lifecycle state of a task in Drift.
enum TaskStatus {
  active,
  completed,
  deleted,
}

