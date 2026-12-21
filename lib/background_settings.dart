import 'dart:io';

import 'package:flutter/services.dart';

/// Android's own battery screen for this app.
///
/// The background check is a WorkManager job, and Android decides when it
/// really runs. On a phone that manages apps aggressively - Infinix, Tecno,
/// itel and the rest of the Transsion family worst of all - the check can be
/// delayed for hours or never run until the app is opened again. The two things
/// that help are the system's battery-optimisation screen and the phone's own
/// protected-apps list, and both belong to the user, not to the app: this only
/// opens the screen he needs.
const MethodChannel _channel = MethodChannel('m.shaban/abi');

Future<bool> openBatterySettings() async {
  if (!Platform.isAndroid) return false;
  try {
    return await _channel.invokeMethod<bool>('batterySettings') ?? false;
  } catch (_) {
    return false;
  }
}
