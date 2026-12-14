import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class LaterTodayList extends StatelessWidget {
  const LaterTodayList({
    super.key,
    required this.header,
    required this.items,
    required this.nowLocal,
    required this.onPromote,
    required this.onDone,
    required this.onDelete,
  });

  final String header;
  final List<RankedTask> items;
  final DateTime nowLocal;
  final ValueChanged<Task> onPromote;
  final ValueChanged<Task> onDone;
  final ValueChanged<Task> onDelete;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

