import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/features/home/presentation/home_screen.dart';

class LazyLockApp extends StatelessWidget {
  const LazyLockApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LazyLock',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const HomeScreen(),
    );
  }
}
