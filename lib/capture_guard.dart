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
