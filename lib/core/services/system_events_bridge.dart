import 'package:flutter/services.dart';

/// Bridge to native Android system queries (screen interactive / timezone changes).
abstract interface class SystemEventsBridge {
  Future<bool> isScreenInteractive();
  void setTimezoneChangeHandler(Future<void> Function()? onTimezoneChanged);
}

class MethodChannelSystemEventsBridge implements SystemEventsBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.lazylock/system_events',
  );

