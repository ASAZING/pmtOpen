import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Controls the Android foreground service notification while a database
/// connection or Teleport tunnel is active.
class TunnelKeepAlive {
  static const _channel = MethodChannel('com.openpsg/keepalive');

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<void> start({
    required String title,
    required String subtitle,
  }) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('startKeepAlive', {
        'title': title,
        'subtitle': subtitle,
      });
    } catch (e) {
      debugPrint('OpenPSG keepAlive start warning: $e');
    }
  }

  static Future<void> stop() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopKeepAlive');
    } catch (e) {
      debugPrint('OpenPSG keepAlive stop warning: $e');
    }
  }
}
