import 'dart:io';

import 'package:flutter/services.dart';

/// Whether the copy installed on this phone was installed from split APKs.
///
/// It matters exactly once: a phone that installed the old split build cannot
/// take a single universal APK over it, whatever the version code says. Asking
/// the package manager is the only honest way to know, and it is the difference
/// between telling him "this one update needs a reinstall" and letting Android
/// answer with its generic "app not installed".
const MethodChannel _channel = MethodChannel('m.shaban/abi');

Future<List<String>> installedSplits() async {
  if (!Platform.isAndroid) return const <String>[];
  try {
    final names = await _channel.invokeListMethod<String>('installedSplits');
    return names ?? const <String>[];
  } catch (_) {
    // Unknown is treated as "no splits": the install is attempted, which is
    // the same thing that would have happened before this check existed.
    return const <String>[];
  }
}
