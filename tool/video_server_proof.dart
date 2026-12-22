// Independent proof of the player's server side, using the app's own code.
//
// Builds a real .mshv from a real mp4, starts VideoServer, then fetches it with
// a plain HTTP client and compares the bytes with the original video: whole
// file, a mid-file range, a suffix range, and a range that is not 16-byte
// aligned. Fails loudly if anything is off.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:m_shaban_app/mshv.dart';

Future<void> main() async {
  final plain = File('/tmp/sample.mp4').readAsBytesSync();
  final rnd = Random(7);
  final key = Uint8List.fromList(List<int>.generate(32, (_) => rnd.nextInt(256)));
  final iv = Uint8List.fromList(List<int>.generate(16, (_) => rnd.nextInt(256)));

  // Encrypt exactly as the encryptor does: AES-256-CTR over the whole file.
  final cipherText = AesCtr.xor(key, iv, plain, 0);

  final header = BytesBuilder();
  header.add(ascii.encode('MSHVID01'));
  final meta = ByteData(32);
  meta.setUint16(0, 1, Endian.little); // version
  meta.setUint16(2, 1, Endian.little); // cipher: AES-256-CTR
  meta.setUint32(4, 0, Endian.little); // reserved
  header.add(meta.buffer.asUint8List(0, 8));
  header.add(iv);
  final sizeField = ByteData(8)..setUint64(0, plain.length, Endian.little);
  header.add(sizeField.buffer.asUint8List());

  final file = File('/tmp/proof.mshv');
  file.writeAsBytesSync(header.toBytes() + cipherText);
  stdout.writeln('built ${file.path}: ${file.lengthSync()} bytes on disk, '
      'declared plaintext size ${plain.length}');

  final source = await MshvSource.open(
    file,
    MshvKey(key: key, iv: iv, output: 'mp4.1', size: plain.length),
  );
  final server = await VideoServer.start(source);
  stdout.writeln('server on ${server.streamUri}');

  var failures = 0;
  Future<void> check(String name, Map<String, String>? headers,
      int expectStart, int expectLen) async {
    final client = HttpClient();
    final req = await client.getUrl(server.streamUri);
    headers?.forEach((k, v) => req.headers.set(k, v));
    final res = await req.close();
    final got = <int>[];
    await for (final chunk in res) {
      got.addAll(chunk);
    }
    final want = plain.sublist(expectStart, expectStart + expectLen);
    final same = got.length == want.length &&
        List.generate(want.length, (i) => got[i] == want[i]).every((x) => x);
    final cl = res.headers.value(HttpHeaders.contentLengthHeader);
    stdout.writeln('$name: status ${res.statusCode} '
        'content-length=$cl got=${got.length} want=${want.length} '
        'bytes-identical=$same');
    if (!same) failures++;
    if (res.statusCode == 200 && cl != '${plain.length}') {
      stdout.writeln('  !! content-length does not equal the declared size');
      failures++;
    }
    client.close(force: true);
  }

  await check('whole file', null, 0, plain.length);
  await check('range 0-', {'Range': 'bytes=0-'}, 0, plain.length);
  await check('range mid (1000-2999)', {'Range': 'bytes=1000-2999'}, 1000, 2000);
  await check('range unaligned (12345-12360)', {'Range': 'bytes=12345-12360'}, 12345, 16);
  await check('suffix (last 1000)', {'Range': 'bytes=-1000'}, plain.length - 1000, 1000);

  await VideoServer.stop();
  stdout.writeln(failures == 0 ? 'ALL CHECKS PASSED' : 'FAILURES: $failures');
  exit(failures == 0 ? 0 : 1);
}
