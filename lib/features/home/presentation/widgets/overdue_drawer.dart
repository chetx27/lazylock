import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class OverdueDrawer extends StatefulWidget {
  const OverdueDrawer({
    super.key,
    required this.items,
    required this.nowLocal,
    required this.onPushAllToTonight,
    required this.onDone,
    required this.onPushSingleToTonight,
  });

  final List<RankedTask> items;
  final DateTime nowLocal;
  final VoidCallback onPushAllToTonight;
  final ValueChanged<Task> onDone;
  final ValueChanged<Task> onPushSingleToTonight;

  @override
  State<OverdueDrawer> createState() => _OverdueDrawerState();
}

class _OverdueDrawerState extends State<OverdueDrawer> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

