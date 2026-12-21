// Proves the streaming path end to end without a phone or an emulator:
// the package file opens with the package key, the encrypted lesson goes in,
// a normal HTTP GET comes out, and the bytes that come out are the original
// video byte for byte — including after a seek.
// Not part of the app.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/mshv.dart';

const _dir = '/tmp/mshvtest';
const _demoPackageKey =
    'f48100a051eda25c43d92d37f7a1ff689bbda3930027e4e2890df334d7069f8c';

Uint8List _key() {
  final out = Uint8List(32);
  for (var i = 0; i < 32; i++) {
    out[i] = int.parse(_demoPackageKey.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

Map<String, dynamic> _envelope() =>
    jsonDecode(File('assets/demo/hvac.mshpkg').readAsStringSync()) as Map<String, dynamic>;

Future<Uint8List> _get(Uri uri, {String? range}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    final response = await request.close();
    final chunks = <int>[];
    await for (final chunk in response) {
      chunks.addAll(chunk);
    }
    return Uint8List.fromList(chunks);
  } finally {
    client.close(force: true);
  }
}

Future<int> _status(Uri uri, {String? range}) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// The sample lesson is a debug-only asset and is not shipped in a
/// release tree, so these tests skip themselves when it is absent.
final bool _hasDemo = File('assets/demo/sample.mshv').existsSync();

void main() {
  test(skip: !_hasDemo, 'a streamed course file is the original, byte for byte', () async {
    final original = File('$_dir/sample.mp4').readAsBytesSync();

    final package = MshvPackage.open(_envelope(), _key());
    expect(package.id, 'hvac');
    expect(package.files.length, 1);

    final source = await MshvSource.open(File('assets/demo/sample.mshv'), package.files.first);
    expect(source.length, original.length);
    expect(sha256.convert(await source.read(0, source.length)).toString(),
        sha256.convert(original).toString());

    final server = await VideoServer.start(source);

    final page = await _get(server.pageUri);
    expect(utf8.decode(page), contains('<video'));

    // The whole file, the way a player that seeks to the start asks for it.
    final whole = await _get(server.streamUri);
    expect(whole.length, original.length);
    expect(sha256.convert(whole).toString(), sha256.convert(original).toString());
    File('$_dir/served.mp4').writeAsBytesSync(whole);

    // A seek into the middle: the counter jumps, the bytes still match.
    const from = 200000;
    final tail = await _get(server.streamUri, range: 'bytes=$from-');
    expect(tail.length, original.length - from);
    expect(sha256.convert(tail).toString(),
        sha256.convert(original.sublist(from)).toString());
    expect(await _status(server.streamUri, range: 'bytes=$from-'), 206);

    // A bounded range, the way a player fills its buffer.
    final window = await _get(server.streamUri, range: 'bytes=65536-131071');
    expect(window.length, 65536);
    expect(sha256.convert(window).toString(),
        sha256.convert(original.sublist(65536, 131072)).toString());

    await VideoServer.stop();
  });

  test(skip: !_hasDemo, 'the wrong package key opens nothing', () {
    final wrong = Uint8List(32)..fillRange(0, 32, 7);
    expect(() => MshvPackage.open(_envelope(), wrong), throwsA(anything));
  });

  test(skip: !_hasDemo, 'a renamed package file fails instead of opening the wrong section', () {
    final renamed = Map<String, dynamic>.from(_envelope())..['package'] = 'fire';
    expect(() => MshvPackage.open(renamed, _key()), throwsA(anything));
  });

  test(skip: !_hasDemo, 'the wrong file key produces the wrong bytes, never the video', () async {
    final original = File('$_dir/sample.mp4').readAsBytesSync();
    final right = MshvPackage.open(_envelope(), _key()).files.first;
    final wrong = MshvKey(
      key: Uint8List.fromList(List<int>.generate(32, (i) => (i * 7 + 3) & 0xff)),
      iv: right.iv,
    );
    final source = await MshvSource.open(File('assets/demo/sample.mshv'), wrong);
    final bytes = await source.read(0, source.length);
    expect(sha256.convert(bytes).toString(),
        isNot(sha256.convert(original).toString()));
    await source.close();
  });
}
