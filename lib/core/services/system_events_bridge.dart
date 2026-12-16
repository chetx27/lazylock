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

  @override
  Future<bool> isScreenInteractive() async {
    try {
      final result = await _channel.invokeMethod<bool>('isScreenInteractive');
      return result ?? true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
    }
  }

  @override
  void setTimezoneChangeHandler(Future<void> Function()? onTimezoneChanged) {
    if (onTimezoneChanged == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onTimezoneChanged') {
        await onTimezoneChanged();
      }
    });
  }
}
