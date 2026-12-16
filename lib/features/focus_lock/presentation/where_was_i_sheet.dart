import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/haptics.dart';

class WhereWasISheet extends StatefulWidget {
  const WhereWasISheet({
    super.key,
    required this.taskTitle,
    this.initialNote,
  });

  final String taskTitle;
  final String? initialNote;

  /// Returns the saved note string, or `null` if skipped.
  static Future<String?> show(
    BuildContext context, {
    required String taskTitle,
    String? initialNote,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => WhereWasISheet(
        taskTitle: taskTitle,
        initialNote: initialNote,
      ),
    );
  }

  @override
  State<WhereWasISheet> createState() => _WhereWasISheetState();
}

class _WhereWasISheetState extends State<WhereWasISheet> {
  static const List<String> _starterChips = [
    'Fixing bug in ',
    'Next: write tests',
    'Stuck on edge case: ',
    'Push & open PR',
  ];

  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _applyStarter(String starter) {
    unawaited(LazyHaptics.chipLockedIn());
    _controller.value = TextEditingValue(
      text: starter,
      selection: TextSelection.collapsed(offset: starter.length),
    );
    setState(() {});
  }

  void _save() {
    final trimmed = _controller.text.trim();
    Navigator.of(context).pop(trimmed.isEmpty ? null : trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

