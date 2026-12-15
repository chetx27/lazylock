import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PermissionStatusSnapshot {
  const PermissionStatusSnapshot({
    required this.notificationsGranted,
    required this.exactAlarmsGranted,
    required this.hasPromptedNotifications,
    required this.exactAlarmBannerDismissed,
  });

  final bool notificationsGranted;
  final bool exactAlarmsGranted;
  final bool hasPromptedNotifications;
  final bool exactAlarmBannerDismissed;

  bool get shouldShowExactAlarmBanner =>
      notificationsGranted && !exactAlarmsGranted && !exactAlarmBannerDismissed;
}

/// Manages Android 12-15+ notification & exact-alarm permissions gracefully.
class PermissionService {
  PermissionService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _keyPromptedNotifications =
      'lazylock_prompted_notifications_v1';
  static const String _keyDismissedExactBanner =
      'lazylock_dismissed_exact_banner_v1';

  final FlutterLocalNotificationsPlugin _plugin;

  Future<PermissionStatusSnapshot> checkStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    final notificationsGranted =
        await android?.areNotificationsEnabled() ?? true;
    final exactAlarmsGranted =
        await android?.canScheduleExactNotifications() ?? true;

    return PermissionStatusSnapshot(
      notificationsGranted: notificationsGranted,
      exactAlarmsGranted: exactAlarmsGranted,
      hasPromptedNotifications:
          prefs.getBool(_keyPromptedNotifications) ?? false,
      exactAlarmBannerDismissed:
          prefs.getBool(_keyDismissedExactBanner) ?? false,
    );
  }

  Future<bool> shouldPromptAfterFirstTask() async {
    final snapshot = await checkStatus();
    return !snapshot.notificationsGranted && !snapshot.hasPromptedNotifications;
  }

