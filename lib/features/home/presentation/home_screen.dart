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

