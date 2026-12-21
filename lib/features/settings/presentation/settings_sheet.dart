import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/settings/application/settings_controller.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';

class SettingsSheet extends ConsumerStatefulWidget {
  const SettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => const SettingsSheet(),
    );
  }

  @override
  ConsumerState<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<SettingsSheet> {
  final TextEditingController _leetcodeController = TextEditingController();
  final TextEditingController _githubController = TextEditingController();
  bool _hydratedUsernames = false;
  bool _savingUsernames = false;

  @override
  void dispose() {
    _leetcodeController.dispose();
    _githubController.dispose();
    super.dispose();
  }

  Future<void> _saveProfiles() async {
    if (_savingUsernames) return;
    setState(() => _savingUsernames = true);
    final msgs = await ref.read(streakControllerProvider.notifier).saveUsernames(
          leetcodeUsername: _leetcodeController.text,
          githubUsername: _githubController.text,
        );
    if (!mounted) return;
    setState(() => _savingUsernames = false);

    final feedback = msgs.isNotEmpty
        ? msgs.join(' · ')
        : 'Public streak profiles saved & synced.';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(feedback)));
  }

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(userSettingsStreamProvider);
    final permissionsAsync = ref.watch(permissionStatusProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space20,
            AppTokens.space12,
            AppTokens.space20,
            AppTokens.space24,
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
              const SizedBox(height: AppTokens.space20),
              Text('Guardrails & Streaks', style: AppTypography.headline()),
              const SizedBox(height: 4),
              Text(
                'Zero pings inside Sleep Hours. Zero passwords, tokens, or OAuth.',
                style: AppTypography.caption(),
              ),
              const SizedBox(height: AppTokens.space20),
              settingsAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(AppTokens.space24),
                    child: CircularProgressIndicator(color: AppColors.lime),
                  ),
                ),
                error: (err, _) => Text(
                  'Failed to load settings: $err',
                  style: AppTypography.body(color: AppColors.deepFried),
                ),
                data: (settings) {
                  if (!_hydratedUsernames) {
                    _leetcodeController.text = settings.leetcodeUsername ?? '';
                    _githubController.text = settings.githubUsername ?? '';
                    _hydratedUsernames = true;
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeader('ZERO-AUTH STREAK PROFILES'),
                      const SizedBox(height: AppTokens.space8),
                      _SettingsGroup(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(AppTokens.space16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HandleField(
                                  controller: _leetcodeController,
                                  label: 'LeetCode public username',
                                  hint: 'e.g. tourist',
                                ),
                                const SizedBox(height: AppTokens.space12),
                                _HandleField(
                                  controller: _githubController,
                                  label: 'GitHub public username',
                                  hint: 'e.g. chetx27',
                                ),
                                const SizedBox(height: AppTokens.space12),
                                FilledButton(
                                  onPressed:
                                      _savingUsernames ? null : _saveProfiles,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.lime,
                                    foregroundColor: AppColors.onLime,
                                    minimumSize: const Size.fromHeight(48),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: Text(
                                    _savingUsernames
                                        ? 'Syncing...'
                                        : 'Save & Sync Streaks',
                                    style: AppTypography.bodySemiBold(
                                      color: AppColors.onLime,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTokens.space16),
                      _SectionHeader('SLEEP & REMINDERS'),
                      const SizedBox(height: AppTokens.space8),
                      _SettingsGroup(
                        children: [
                          _TimeSettingRow(
                            label: 'Sleep starts',
                            sublabel: 'Quiet Hours begin',
                            minutesFromMidnight:
                                settings.sleepStartMinutesFromMidnight,
                            onTap: () async {
                              final picked = await _pickMinutes(
                                context,
                                settings.sleepStartMinutesFromMidnight,
                              );
                              if (picked != null) {
                                await controller.updateSleepWindow(
                                  startMinutesFromMidnight: picked,
                                  endMinutesFromMidnight:
                                      settings.sleepEndMinutesFromMidnight,
                                );
                              }
                            },
                          ),
                          const Divider(color: AppColors.cardBorder, height: 1),
                          _TimeSettingRow(
                            label: 'Wake time',
                            sublabel: 'Deferred pings fire +15m after',
                            minutesFromMidnight:
                                settings.sleepEndMinutesFromMidnight,
                            onTap: () async {
                              final picked = await _pickMinutes(
                                context,
                                settings.sleepEndMinutesFromMidnight,
                              );
                              if (picked != null) {
                                await controller.updateSleepWindow(
                                  startMinutesFromMidnight:
                                      settings.sleepStartMinutesFromMidnight,
                                  endMinutesFromMidnight: picked,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTokens.space12),
                      _SettingsGroup(
                        children: [
                          _TimeSettingRow(
                            label: 'Last Call alert',
                            sublabel: 'Final nudge for tasks due today',
                            minutesFromMidnight:
                                settings.lastCallMinutesFromMidnight,
                            onTap: () async {
                              final picked = await _pickMinutes(
                                context,
                                settings.lastCallMinutesFromMidnight,
                              );
                              if (picked != null) {
                                await controller.updateLastCallMinutes(picked);
                              }
                            },
                          ),
                          const Divider(color: AppColors.cardBorder, height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppTokens.space16,
                              vertical: AppTokens.space12,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: settings.nightCheckEnabled
                                        ? () async {
                                            final picked = await _pickMinutes(
                                              context,
                                              settings
                                                  .nightCheckMinutesFromMidnight,
                                            );
                                            if (picked != null) {
                                              await controller.updateNightCheck(
                                                minutesFromMidnight: picked,
                                              );
                                            }
                                          }
                                        : null,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Night Check digest',
                                          style: AppTypography.bodySemiBold(),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          settings.nightCheckEnabled
                                              ? 'Daily summary at ${QuietHoursCalculator.formatMinutesFromMidnight(settings.nightCheckMinutesFromMidnight)}'
                                              : 'Disabled',
                                          style: AppTypography.caption(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Switch.adaptive(
                                  value: settings.nightCheckEnabled,
                                  activeColor: AppColors.onLime,
                                  activeTrackColor: AppColors.lime,
                                  inactiveThumbColor: AppColors.textSecondary,
                                  inactiveTrackColor: AppColors.surfaceCard,
                                  onChanged: (val) =>
                                      controller.updateNightCheck(
                                    enabled: val,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppTokens.space16),
              permissionsAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
                data: (perm) => _SettingsGroup(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppTokens.space16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _StatusDot(granted: perm.notificationsGranted),
                              const SizedBox(width: 8),
                              Text(
                                perm.notificationsGranted
                                    ? 'Notifications enabled'
                                    : 'Notifications blocked',
                                style: AppTypography.bodySemiBold(),
                              ),
                              const Spacer(),
                              if (!perm.notificationsGranted)
                                TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(permissionServiceProvider)
                                        .requestNotificationsPermission();
                                    ref.invalidate(permissionStatusProvider);
                                    await ref
                                        .read(tasksControllerProvider.notifier)
                                        .syncReminders();
                                  },
                                  child: Text(
                                    'Allow',
                                    style: AppTypography.label(
                                      color: AppColors.lime,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _StatusDot(granted: perm.exactAlarmsGranted),
                              const SizedBox(width: 8),
                              Text(
                                perm.exactAlarmsGranted
                                    ? 'Exact alarm timing active'
                                    : 'Inexact timing (may delay a few mins)',
                                style: AppTypography.caption(),
                              ),
                              const Spacer(),
                              if (!perm.exactAlarmsGranted)
                                TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(permissionServiceProvider)
                                        .requestExactAlarmsPermission();
                                    ref.invalidate(permissionStatusProvider);
                                    await ref
                                        .read(tasksControllerProvider.notifier)
                                        .syncReminders();
                                  },
                                  child: Text(
                                    'Enable',
                                    style: AppTypography.label(
                                      color: AppColors.lime,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppTokens.space12),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                unawaited(LazyHaptics.chipLockedIn());
                                await ref
                                    .read(tasksControllerProvider.notifier)
                                    .sendTestReminderIn5Seconds();
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Test nudge armed — firing in 5 seconds.',
                                        ),
                                      ),
                                    );
                                }
                              },
                              icon: const Icon(
                                Icons.notifications_active_outlined,
                                size: 18,
                                color: AppColors.lime,
                              ),
                              label: Text(
                                'Test shade actions (5s)',
                                style: AppTypography.bodySemiBold(
                                  color: AppColors.lime,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                  color: AppColors.limeBorderActive,
                                ),
                                backgroundColor: AppColors.limeSubtle,
                                minimumSize: const Size.fromHeight(
                                  AppTokens.minTouchTarget,
                                ),
                                shape: const StadiumBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<int?> _pickMinutes(BuildContext context, int currentMinutes) async {
    final initial = TimeOfDay(
      hour: (currentMinutes ~/ 60) % 24,
      minute: currentMinutes % 60,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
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
    if (picked == null) return null;
    return picked.hour * 60 + picked.minute;
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: AppTypography.label(color: AppColors.textSecondary)
            .copyWith(fontSize: 11, letterSpacing: 0.9),
      ),
    );
  }
}

class _HandleField extends StatelessWidget {
  const _HandleField({
    required this.controller,
    required this.label,
    required this.hint,
  });

  final TextEditingController controller;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: AppTypography.mono(fontSize: 14),
      cursorColor: AppColors.lime,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppTypography.caption(),
        hintText: hint,
        hintStyle: AppTypography.mono(
          fontSize: 13,
          color: AppColors.textTertiary,
        ),
        prefixText: '@',
        prefixStyle: AppTypography.mono(
          fontSize: 14,
          color: AppColors.lime,
        ),
        filled: true,
        fillColor: AppColors.surfaceCard,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.limeBorderActive),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCardActive,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(children: children),
    );
  }
}

class _TimeSettingRow extends StatelessWidget {
  const _TimeSettingRow({
    required this.label,
    required this.sublabel,
    required this.minutesFromMidnight,
    required this.onTap,
  });

  final String label;
  final String sublabel;
  final int minutesFromMidnight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusCard),
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AppTokens.minTouchTarget + 12,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.space16,
          vertical: AppTokens.space12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppTypography.bodySemiBold()),
                  const SizedBox(height: 2),
                  Text(sublabel, style: AppTypography.caption()),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Text(
                QuietHoursCalculator.formatMinutesFromMidnight(
                  minutesFromMidnight,
                ),
                style: AppTypography.mono(
                  fontSize: 12,
                  color: AppColors.lime,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.granted});

  final bool granted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: granted ? AppColors.lime : AppColors.sweating,
      ),
    );
  }
}
