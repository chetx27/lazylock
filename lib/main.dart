import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/app.dart';
import 'package:lazylock/core/services/background_sync_service.dart';
import 'package:lazylock/core/services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.initialize();
  await BackgroundSyncService.initialize();
  runApp(
    const ProviderScope(
      child: LazyLockApp(),
    ),
  );
}
