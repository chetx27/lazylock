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

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppTokens.space20,
          AppTokens.space12,
          AppTokens.space20,
          bottomInset + AppTokens.space20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space16),
            Text(
              'Where did you leave off?',
              style: AppTypography.headline(),
            ),
            const SizedBox(height: 4),
            Text(
              '${CopyBank.whereWasIPrompt} (${widget.taskTitle})',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(),
            ),
            const SizedBox(height: AppTokens.space16),
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space8,
              children: [
                for (final chip in _starterChips)
                  ActionChip(
                    onPressed: () => _applyStarter(chip),
                    backgroundColor: AppColors.surfaceCardActive,
                    side: const BorderSide(color: AppColors.cardBorder),
                    shape: const StadiumBorder(),
                    label: Text(
                      chip.trim(),
                      style: AppTypography.caption(color: AppColors.textPrimary),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.space12),
            TextField(
              controller: _controller,
              autofocus: true,
              style: AppTypography.body(),
              cursorColor: AppColors.lime,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'e.g. Fixing DP base case on line 42',
                hintStyle: AppTypography.body(color: AppColors.textTertiary),
                filled: true,
                fillColor: AppColors.surfaceCardActive,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.limeBorderActive),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space16),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(null),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(72, AppTokens.minTouchTarget),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'Skip',
                    style: AppTypography.body(color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: AppTokens.space12),
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.lime,
                      foregroundColor: AppColors.onLime,
                      minimumSize: const Size.fromHeight(
                        AppTokens.minTouchTarget,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Save Breadcrumb',
                      style: AppTypography.bodySemiBold(color: AppColors.onLime),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
