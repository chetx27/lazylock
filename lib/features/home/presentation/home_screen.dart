import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';
import 'package:lazylock/features/home/presentation/widgets/later_today_list.dart';
import 'package:lazylock/features/home/presentation/widgets/now_hero_card.dart';
import 'package:lazylock/features/home/presentation/widgets/overdue_drawer.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';
import 'package:lazylock/features/quick_add/presentation/quick_add_sheet.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bucketsAsync = ref.watch(homeBucketsProvider);
    final lockState = ref.watch(lockVisualStateProvider);
    final nowLocal = ref.watch(clockServiceProvider).nowLocal();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            RefreshIndicator(
              color: AppColors.lime,
              backgroundColor: AppColors.surfaceCardActive,
              onRefresh: () async {
                ref.invalidate(clockTickProvider);
                await Future<void>.delayed(const Duration(milliseconds: 200));
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space20,
                        AppTokens.space12,
                        AppTokens.space20,
                        AppTokens.space20,
                      ),
                      child: _TopBar(lockState: lockState),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space20,
                    ),
                    sliver: bucketsAsync.when(
                      loading: () => const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.lime,
                          ),
                        ),
                      ),
                      error: (err, _) => SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Local storage hiccup: $err',
                            style: AppTypography.body(
                              color: AppColors.deepFried,
                            ),
                          ),
                        ),
                      ),
                      data: (buckets) => _buildBody(
                        context: context,
                        ref: ref,
                        buckets: buckets,
                        nowLocal: nowLocal,
                        lockState: lockState,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 112),
                  ),
                ],
              ),
            ),
            // Persistent Bottom Quick-Add Capsule
            Positioned(
              left: AppTokens.space20,
              right: AppTokens.space20,
              bottom: AppTokens.space16,
              child: _BottomQuickAddBar(
                onTap: () => QuickAddSheet.show(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required WidgetRef ref,
    required HomeTaskBuckets buckets,
    required DateTime nowLocal,
    required LockVisualState lockState,
  }) {
    if (buckets.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _EmptyHomeView(
          lockState: lockState,
          onQuickAdd: () => QuickAddSheet.show(context),
        ),
      );
    }

