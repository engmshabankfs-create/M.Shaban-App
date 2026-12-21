import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import 'mshv.dart';

/// True only in builds that carry the sample lesson.
const bool kHasDemo = true;

/// The package key for the bundled sample lesson. This is a test pattern, not
/// course material: it exists so the player can be seen working before the
/// encryptor has produced a real lesson. Remove it with the sample.
const String _demoPackageKey =
    'f48100a051eda25c43d92d37f7a1ff689bbda3930027e4e2890df334d7069f8c';

/// Opens the bundled sample lesson. Same path as a real one: package key,
/// sealed manifest, per-file key, stream.
Future<MshvSource> openDemoLesson() async {
  final key = Uint8List(32);
  for (var i = 0; i < 32; i++) {
    key[i] = int.parse(_demoPackageKey.substring(i * 2, i * 2 + 2), radix: 16);
  }
  final envelope = jsonDecode(
    await rootBundle.loadString('assets/demo/hvac.mshpkg'),
  ) as Map<String, dynamic>;
  final package = MshvPackage.open(envelope, key);
  final whole = (await rootBundle.load('assets/demo/sample.mshv')).buffer.asUint8List();
  return MshvSource.bytes(whole, package.files.first);
}

