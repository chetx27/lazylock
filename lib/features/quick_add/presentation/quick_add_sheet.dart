import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/cooked_meter/application/cooked_meter_providers.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key});

  /// Returns `true` when the caller should show the calm notification
  /// permission explanation sheet right after task creation.
  static Future<bool> show(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => const QuickAddSheet(),
    );
    return result ?? false;
  }

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final TextEditingController _controller = TextEditingController();
  late ParsedTaskDraft _draft;
  String? _lastTimeChipLabel;
  bool _needsTimeHighlight = false;
  bool _isSaving = false;
  int? _calibratedMinutesOverride;

  @override
  void initState() {
    super.initState();
    _draft = TaskNlpParser.parse(
      '',
      nowLocal: ref.read(clockServiceProvider).nowLocal(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final parsed = TaskNlpParser.parse(value, nowLocal: nowLocal);

    if (parsed.timeChipLabel != null &&
        parsed.timeChipLabel != _lastTimeChipLabel) {
      unawaited(LazyHaptics.chipLockedIn());
    }
    _lastTimeChipLabel = parsed.timeChipLabel;

    setState(() {
      _draft = parsed;
      if (parsed.hasExplicitTime) {
        _needsTimeHighlight = false;
      }
    });
  }

  Future<void> _save({DateTime? overrideDueLocal}) async {
    if (_isSaving) return;
    if (_draft.cleanTitle.trim().isEmpty) return;

    if (!_draft.hasExplicitTime && overrideDueLocal == null) {
      unawaited(LazyHaptics.lockedResistance());
      setState(() => _needsTimeHighlight = true);
      return;
    }

    setState(() => _isSaving = true);
    final effectiveDraft = _calibratedMinutesOverride != null
        ? ParsedTaskDraft(
            rawInput: _draft.rawInput,
            cleanTitle: _draft.cleanTitle,
            dueAtLocal: _draft.dueAtLocal,
            hasExplicitTime: _draft.hasExplicitTime,
            timeChipLabel: _draft.timeChipLabel,
            rolledToTomorrow: _draft.rolledToTomorrow,
            recurrenceRule: _draft.recurrenceRule,
            recurrenceLabel: _draft.recurrenceLabel,
            estimatedMinutes: _calibratedMinutesOverride!,
            hasExplicitDuration: true,
            kind: _draft.kind,
          )
        : _draft;
    final shouldPromptNotifications = await ref
        .read(tasksControllerProvider.notifier)
        .createTaskFromDraft(effectiveDraft, overrideDueLocal: overrideDueLocal);

    if (mounted) {
      Navigator.of(context).pop(shouldPromptNotifications);
    }
  }

  Future<void> _pickCustomTime() async {
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: nowLocal,
      firstDate: DateTime(nowLocal.year, nowLocal.month, nowLocal.day),
      lastDate: nowLocal.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.lime,
              onPrimary: AppColors.onLime,
              surface: AppColors.surfaceCardActive,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        nowLocal.add(const Duration(hours: 1)),
      ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.lime,
              onPrimary: AppColors.onLime,
              surface: AppColors.surfaceCardActive,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedTime == null || !mounted) return;

    var combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    if (!combined.isAfter(nowLocal)) {
      combined = nowLocal.add(const Duration(minutes: 15));
    }
    await _save(overrideDueLocal: combined);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final hasText = _draft.cleanTitle.isNotEmpty;
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final timeTruth = ref.watch(timeTruthProfileProvider);
    final shownMinutes = _calibratedMinutesOverride ?? _draft.estimatedMinutes;
    final canSuggestTruth = hasText &&
        timeTruth.shouldShowSuggestion &&
        _calibratedMinutesOverride == null &&
        timeTruth.calibrate(_draft.estimatedMinutes) != _draft.estimatedMinutes;

    return Padding(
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
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  style: AppTypography.headline(),
                  cursorColor: AppColors.lime,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    hintText: CopyBank.quickAddPlaceholder,
                    hintStyle: AppTypography.headline(
                      color: AppColors.textTertiary,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space12),
              if (hasText && _draft.hasExplicitTime)
                FilledButton(
                  onPressed: _isSaving ? null : () => _save(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.lime,
                    foregroundColor: AppColors.onLime,
                    minimumSize: const Size(56, AppTokens.minTouchTarget),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space16,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'ADD',
                    style: AppTypography.label(color: AppColors.onLime),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.space12),
          // Live Inline Parsing Preview Chips
          if (hasText)
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space8,
              children: [
                if (_draft.hasExplicitTime && _draft.timeChipLabel != null)
                  _ParsedTokenChip(
                    label: _draft.rolledToTomorrow
                        ? 'Due: ${_draft.timeChipLabel} (Tomorrow)'
                        : 'Due: ${_draft.timeChipLabel}',
                    highlighted: true,
                  ),
                if (_draft.recurrenceLabel != null)
                  _ParsedTokenChip(
                    label: 'Repeat: ${_draft.recurrenceLabel}',
                    highlighted: true,
                  ),
                _ParsedTokenChip(
                  label: 'Est: ${shownMinutes}m',
                  highlighted:
                      _draft.hasExplicitDuration ||
                      _calibratedMinutesOverride != null,
                ),
                if (_draft.kind == TaskKind.leetcode)
                  const _ParsedTokenChip(
                    label: 'Type: LeetCode',
                    highlighted: true,
                  )
                else if (_draft.kind == TaskKind.gitProject)
                  const _ParsedTokenChip(
                    label: 'Type: Git',
                    highlighted: true,
                  ),
              ],
            ),
          if (canSuggestTruth) ...[
            const SizedBox(height: AppTokens.space8),
            InkWell(
              onTap: () {
                unawaited(LazyHaptics.chipLockedIn());
                setState(() {
                  _calibratedMinutesOverride =
                      timeTruth.calibrate(_draft.estimatedMinutes);
                });
              },
              borderRadius: BorderRadius.circular(AppTokens.radiusPill),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  timeTruth.suggestionCopy(_draft.estimatedMinutes),
                  style: AppTypography.mono(
                    fontSize: 11.5,
                    color: AppColors.lime,
                  ),
                ),
              ),
            ),
          ],
          // No-Time-Found 1-tap Fallback Row
          if (hasText && !_draft.hasExplicitTime) ...[
            const SizedBox(height: AppTokens.space12),
            Text(
              _needsTimeHighlight
                  ? 'Pick when to hit this:'
                  : 'No time spotted — lock it in:',
              style: AppTypography.caption(
                color: _needsTimeHighlight
                    ? AppColors.lime
                    : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppTokens.space8),
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space8,
              children: [
                _FallbackTimePill(
                  label: 'Tonight',
                  emphasized: _needsTimeHighlight,
                  onTap: () => _save(
                    overrideDueLocal:
                        TaskNlpParser.computeTonightTarget(nowLocal),
                  ),
                ),
                _FallbackTimePill(
                  label: 'Tomorrow',
                  emphasized: _needsTimeHighlight,
                  onTap: () => _save(
                    overrideDueLocal:
                        TaskNlpParser.computeTomorrowTarget(nowLocal),
                  ),
                ),
                _FallbackTimePill(
                  label: 'Pick time',
                  emphasized: false,
                  onTap: _pickCustomTime,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ParsedTokenChip extends StatelessWidget {
  const _ParsedTokenChip({
    required this.label,
    required this.highlighted,
  });

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.limeSubtle : AppColors.surfaceCardActive,
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        border: Border.all(
          color: highlighted ? AppColors.limeBorderActive : AppColors.cardBorder,
        ),
      ),
      child: Text(
        label,
        style: AppTypography.mono(
          fontSize: 12,
          color: highlighted ? AppColors.lime : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _FallbackTimePill extends StatelessWidget {
  const _FallbackTimePill({
    required this.label,
    required this.emphasized,
    required this.onTap,
  });

  final String label;
  final bool emphasized;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: emphasized ? AppColors.lime : AppColors.surfaceCardActive,
      shape: StadiumBorder(
        side: BorderSide(
          color: emphasized ? AppColors.lime : AppColors.cardBorder,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppTokens.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.bodySemiBold(
              color: emphasized ? AppColors.onLime : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
