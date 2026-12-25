import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What Windows says about this window and screen capture.
///
/// The runner sets WDA_EXCLUDEFROMCAPTURE on the app's own window and then
/// reads the value back; this page asks for that read-back instead of guessing
/// from a log file. Nothing here is inferred: either Windows holds the flag or
/// it does not, and the error code says why when it does not.
class CaptureStatus {
  const CaptureStatus({
    required this.applied,
    required this.affinity,
    required this.error,
    required this.build,
    required this.attempts,
  });

  /// WDA_EXCLUDEFROMCAPTURE, the value the read-back must equal.
  static const int excludeFromCapture = 0x11;

  final bool applied;
  final int affinity;
  final int error;
  final int build;
  final int attempts;

  static CaptureStatus? fromMap(Map<dynamic, dynamic>? map) {
    if (map == null) return null;
    return CaptureStatus(
      applied: map['applied'] == true,
      affinity: (map['affinity'] as num?)?.toInt() ?? -1,
      error: (map['error'] as num?)?.toInt() ?? 0,
      build: (map['build'] as num?)?.toInt() ?? 0,
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
    );
  }

  /// The line the About screen shows. The lock is the player's alone now, so
  /// the question this answers is no longer "is the app protected" but "is the
  /// lesson protected, and does this machine allow it at all".
  String playerLabel(bool ar) {
    if (applied) {
      return ar
          ? 'الدرس ممنوع يتصور على الجهاز ده'
          : 'The lesson cannot be captured on this machine';
    }
    if (error == 5) {
      return ar
          ? 'الجهاز رفض حماية الدرس (خطأ 5)'
          : 'This machine refused the lesson lock (error 5)';
    }
    if (error != 0 && attempts > 0) {
      return ar
          ? 'الجهاز رفض حماية الدرس (كود $error)'
          : 'This machine refused the lesson lock (error $error)';
    }
    return ar
        ? 'حماية الدرس بتشتغل جوه المشغل، وباقي التطبيق عادي'
        : 'The lesson is protected while it plays; the rest of the app is not';
  }

  /// One line, in the language the app is showing.
  String label(bool ar) {
    if (applied) {
      return ar ? 'حماية الشاشة: متطبقة' : 'Screen protection: on';
    }
    if (error == 5) {
      return ar
          ? 'حماية الشاشة: مرفوضة (خطأ 5)'
          : 'Screen protection: refused (error 5)';
    }
    if (error != 0) {
      return ar
          ? 'حماية الشاشة: مرفوضة (كود $error)'
          : 'Screen protection: refused (error $error)';
    }
    if (affinity != excludeFromCapture) {
      return ar
          ? 'حماية الشاشة: مش متطبقة (القيمة $affinity)'
          : 'Screen protection: off (value $affinity)';
    }
    return ar ? 'حماية الشاشة: مش متطبقة' : 'Screen protection: off';
  }
}

const MethodChannel _channel = MethodChannel('m.shaban/capture');

/// Reads the state Windows holds, applying it first when [apply] is true.
///
/// Null off Windows, and null on any failure: a status line is never worth
/// failing a screen over.
Future<CaptureStatus?> captureStatus({bool apply = false}) async {
  if (defaultTargetPlatform != TargetPlatform.windows) return null;
  try {
    final map = await _channel.invokeMapMethod<dynamic, dynamic>(
      apply ? 'apply' : 'status',
    );
    return CaptureStatus.fromMap(map);
  } catch (_) {
    return null;
  }
}

/// The Android side of the same idea: FLAG_SECURE on the app's window, set and
/// cleared at runtime over the app's own channel.
const MethodChannel _abi = MethodChannel('m.shaban/abi');

/// Blocks screenshots, screen recording, mirroring and ADB capture - on this
/// app's window only, and only while it is asked for.
///
/// The app itself is capturable: the lock belongs to the lesson player, which
/// asks for it when it opens and gives it back when it closes. Anything else
/// (a tool, the catalogue, the settings) photographs normally.
Future<void> setCaptureLock(bool on) async {
  try {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _abi.invokeMethod<bool>('captureLock', <String, dynamic>{'on': on});
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.windows) {
      await _channel.invokeMethod<dynamic>(
          'capture', <String, dynamic>{'on': on});
    }
  } catch (_) {
    // A lock that cannot be set must never stop a lesson from playing; the
    // player's own screen says whether the platform answered.
  }
}

/// How many times the player has asked for the lock. A release that lands
/// after a newer player opened must not unlock that one.
int _lockGeneration = 0;

/// The player is opening: lock before a single byte of the lesson is served.
Future<void> lockCaptureForPlayer() async {
  _lockGeneration++;
  await setCaptureLock(true);
}

/// The player is closing: the window stays locked until the screen behind it
/// has painted, so the frame on the way out cannot be captured either.
Future<void> releaseCaptureAfterPlayer() async {
  final mine = _lockGeneration;
  await Future<void>.delayed(const Duration(milliseconds: 450));
  if (mine != _lockGeneration) return;
  await setCaptureLock(false);
}
