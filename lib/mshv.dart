import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/api.dart' show AEADParameters, KeyParameter;
import 'package:pointycastle/block/modes/gcm.dart';

/// The `.mshv` container and the `.mshpkg` package files, read-only.
///
/// Everything here follows the encryptor's own spec, byte for byte: the header
/// is little-endian, keys are base64, packages are AES-256-GCM sealed with an
/// AAD that names the package. Where the spec and this file disagree, the spec
/// wins.
///
/// Nothing here ever writes a decrypted byte to a file. The encrypted file
/// stays encrypted, the player is fed over a loopback socket, and the only
/// place plaintext exists is in memory and in that socket, on the student's
/// own machine.
///
/// Header, 40 bytes, little-endian:
///   0  magic        "MSHVID01"
///   8  version      uint16 (1)
///   10 cipher       uint16 (1 = AES-256-CTR)
///   12 reserved     uint32
///   16 iv           16 bytes
///   32 originalSize uint64
class MshvHeader {
  const MshvHeader({
    required this.version,
    required this.cipher,
    required this.iv,
    required this.size,
  });

  final int version;
  final int cipher;
  final Uint8List iv;
  final int size;

  static const int length = 40;

  static MshvHeader parse(Uint8List bytes) {
    if (bytes.length < length) {
      throw const FormatException('short header');
    }
    if (String.fromCharCodes(bytes.sublist(0, 8)) != 'MSHVID01') {
      throw const FormatException('not an M.Shaban course video');
    }
    final data = ByteData.sublistView(bytes);
    final version = data.getUint16(8, Endian.little);
    final cipher = data.getUint16(10, Endian.little);
    if (version != 1) throw const FormatException('unsupported version');
    if (cipher != 1) throw const FormatException('unsupported cipher');
    return MshvHeader(
      version: version,
      cipher: cipher,
      iv: Uint8List.fromList(bytes.sublist(16, 32)),
      size: data.getUint64(32, Endian.little),
    );
  }
}

/// One file's key material, as a package file lists it.
class MshvKey {
  const MshvKey({
    required this.key,
    required this.iv,
    this.output = '',
    this.original = '',
    this.size = 0,
    this.sha256 = '',
  });

  final Uint8List key;
  final Uint8List iv;
  final String output;
  final String original;
  final int size;
  final String sha256;

  factory MshvKey.fromJson(Map<String, dynamic> json) {
    return MshvKey(
      key: base64Decode(json['key'] as String? ?? ''),
      iv: base64Decode(json['iv'] as String? ?? ''),
      output: (json['output'] as String? ?? ''),
      original: (json['original'] as String? ?? ''),
      size: (json['size'] as num?)?.toInt() ?? 0,
      sha256: (json['sha256_original'] as String? ?? '').toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() => {
        'output': output,
        'original': original,
        'key': base64Encode(key),
        'iv': base64Encode(iv),
        'size': size,
        'sha256_original': sha256,
      };
}

/// A package file (`.mshpkg`) opened: the courses inside it, each with its own
/// key.
class MshvPackage {
  const MshvPackage({
    required this.id,
    required this.revision,
    required this.labelAr,
    required this.labelEn,
    required this.files,
  });

  final String id;
  final int revision;
  final String labelAr;
  final String labelEn;
  final List<MshvKey> files;

  /// Opens the envelope with the package key.
  ///
  /// The AAD is built from the envelope's own `package` field, so a file that
  /// was renamed or moved to another package fails here instead of opening the
  /// wrong section.
  static MshvPackage open(Map<String, dynamic> envelope, Uint8List packageKey) {
    final id = envelope['package'] as String? ?? '';
    final aad = ascii.encode('mshaban-package|1|$id');
    final plain = _openGcm(
      packageKey,
      base64Decode(envelope['nonce'] as String? ?? ''),
      base64Decode(envelope['ct'] as String? ?? ''),
      aad,
    );
    final map = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    final files = <MshvKey>[];
    final raw = map['files'];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          files.add(MshvKey.fromJson(entry.cast<String, dynamic>()));
        }
      }
    }
    return MshvPackage(
      id: id,
      revision: (map['revision'] as num?)?.toInt() ?? 0,
      labelAr: map['label_ar'] as String? ?? '',
      labelEn: map['label_en'] as String? ?? '',
      files: files,
    );
  }

  MshvKey? fileFor(String output) {
    for (final file in files) {
      if (file.output == output) return file;
    }
    return null;
  }
}

/// `full.mshpkg`: the package keys themselves, sealed under the full key.
class MshvFull {
  const MshvFull(this.keys);

  final Map<String, Uint8List> keys;

  static MshvFull open(Map<String, dynamic> envelope, Uint8List fullKey) {
    final plain = _openGcm(
      fullKey,
      base64Decode(envelope['nonce'] as String? ?? ''),
      base64Decode(envelope['ct'] as String? ?? ''),
      ascii.encode('mshaban-full|1'),
    );
    final map = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
    final out = <String, Uint8List>{};
    final list = map['packages'];
    if (list is List) {
      for (final entry in list) {
        if (entry is! Map) continue;
        final item = entry.cast<String, dynamic>();
        final id = item['package'] as String? ?? '';
        if (id.isEmpty) continue;
        out[id] = _openGcm(
          fullKey,
          base64Decode(item['nonce'] as String? ?? ''),
          base64Decode(item['ct'] as String? ?? ''),
          ascii.encode('mshaban-full|1|$id'),
        );
      }
    }
    return MshvFull(out);
  }
}

Uint8List _openGcm(Uint8List key, Uint8List nonce, Uint8List sealed, Uint8List aad) {
  final gcm = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(key), 128, nonce, aad));
  return gcm.process(sealed);
}

/// AES-256-CTR with random access.
///
/// Block `i` of the keystream is `AES(key, iv + i)`, the counter read as one
/// 128-bit big-endian number. A seek costs nothing: jump to `offset ~/ 16`, add
/// the block index to the IV, start there.
class AesCtr {
  /// XORs [input] with the keystream for plaintext position [offset].
  static Uint8List xor(Uint8List key, Uint8List iv, Uint8List input, int offset) {
    final engine = AESEngine()..init(true, KeyParameter(key));
    final out = Uint8List(input.length);
    final counter = Uint8List.fromList(iv);
    var skip = offset % 16;
    _addToCounter(counter, offset ~/ 16);
    final keystream = Uint8List(16);
    var written = 0;
    while (written < input.length) {
      engine.processBlock(counter, 0, keystream, 0);
      final take = math.min(16 - skip, input.length - written);
      for (var i = 0; i < take; i++) {
        out[written + i] = input[written + i] ^ keystream[skip + i];
      }
      written += take;
      skip = 0;
      _addToCounter(counter, 1);
    }
    return out;
  }

  /// Adds [value] to a 128-bit big-endian counter, in place.
  static void _addToCounter(Uint8List counter, int value) {
    var carry = value;
    for (var i = 15; i >= 0 && carry > 0; i--) {
      final sum = counter[i] + (carry & 0xff);
      counter[i] = sum & 0xff;
      carry = (carry >> 8) + (sum >> 8);
    }
  }
}

/// An encrypted course file opened for streaming.
class MshvSource {
  MshvSource._(this.file, this.header, this._key, this._raf, this._memory);

  final File? file;
  final MshvHeader header;
  final MshvKey _key;
  final RandomAccessFile? _raf;

  /// Set for a source held in memory: only the app's bundled sample uses this.
  final Uint8List? _memory;

  int get length => header.size;

  static Future<MshvSource> open(File file, MshvKey key) async {
    final raf = await file.open();
    final head = await raf.read(MshvHeader.length);
    final header = MshvHeader.parse(head);
    return MshvSource._(file, header, key, raf, null);
  }

  /// A source held in memory.
  static MshvSource bytes(Uint8List whole, MshvKey key) {
    final header = MshvHeader.parse(whole);
    final body = Uint8List.sublistView(whole, MshvHeader.length);
    return MshvSource._(null, header, key, null, body);
  }

  /// Plaintext bytes `[start, start+count)`, read and decrypted on the spot.
  Future<Uint8List> read(int start, int count) async {
    if (start >= length || count <= 0) return Uint8List(0);
    final end = math.min(start + count, length);
    final memory = _memory;
    if (memory != null) {
      return AesCtr.xor(_key.key, header.iv, Uint8List.sublistView(memory, start, end), start);
    }
    final raf = _raf!;
    await raf.setPosition(MshvHeader.length + start);
    final encrypted = await raf.read(end - start);
    return AesCtr.xor(_key.key, header.iv, encrypted, start);
  }

  Future<void> close() async {
    await _raf?.close();
  }
}

/// Feeds one open course file to a player over loopback.
///
/// The player is a normal HTML5 video element, so it gets a normal URL: ranges,
/// seeking, buffering, all of it. What it never gets is a file — the bytes are
/// decrypted as they are handed over, and the server dies with the page.
class VideoServer {
  VideoServer._(this._server, this._source, this.token);

  final HttpServer _server;
  final MshvSource _source;
  final String token;

  /// What the server actually did, so the player's failure screen can say
  /// whether the video was ever asked for and how many bytes left the socket.
  int requests = 0;
  int bytesServed = 0;
  String lastNote = '';

  int get port => _server.port;

  static VideoServer? _live;

  /// Serves [source] and returns the running server.
  static Future<VideoServer> start(MshvSource source) async {
    await stop();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final token = _randomToken();
    final live = VideoServer._(server, source, token);
    server.listen(live._handle);
    _live = live;
    return live;
  }

  Uri get pageUri => Uri.parse('http://127.0.0.1:${_server.port}/play/$token');

  Uri get streamUri => Uri.parse('http://127.0.0.1:${_server.port}/v/$token');

  static Future<void> stop() async {
    final live = _live;
    _live = null;
    if (live == null) return;
    try {
      await live._server.close(force: true);
    } catch (_) {}
    try {
      await live._source.close();
    } catch (_) {}
  }

  static String _randomToken() {
    final rnd = math.Random.secure();
    final bytes = Uint8List(16);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rnd.nextInt(256);
    }
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    try {
      if (path == '/play/$token') {
        await _servePage(request);
      } else if (path == '/v/$token') {
        await _serveVideo(request);
      } else {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
      }
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _servePage(HttpRequest request) async {
    request.response.headers.contentType = ContentType.html;
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(_page);
    await request.response.close();
  }

  Future<void> _serveVideo(HttpRequest request) async {
    requests++;
    final total = _source.length;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    var start = 0;
    var end = total - 1;
    var partial = false;
    if (range != null && range.startsWith('bytes=')) {
      final spec = range.substring(6).split(',')[0].trim();
      final dash = spec.indexOf('-');
      if (dash >= 0) {
        final from = spec.substring(0, dash);
        final to = spec.substring(dash + 1);
        if (from.isNotEmpty) {
          start = int.tryParse(from) ?? 0;
          if (to.isNotEmpty) end = math.min(int.tryParse(to) ?? end, total - 1);
        } else if (to.isNotEmpty) {
          // A suffix range: the last N bytes.
          final n = int.tryParse(to) ?? 0;
          start = math.max(0, total - n);
        }
        partial = true;
      }
      if (start > end || start >= total) {
        request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        request.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$total');
        await request.response.close();
        return;
      }
    }

    final length = end - start + 1;
    final response = request.response;
    response.statusCode = partial ? HttpStatus.partialContent : HttpStatus.ok;
    response.headers.contentType = ContentType('video', 'mp4');
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (partial) {
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
    }
    response.contentLength = length;
    response.headers.set('Cache-Control', 'no-store');

    // Handed over in chunks so a two-hour lesson never sits in memory whole,
    // and so a player that stops reading does not keep us decrypting.
    const chunk = 256 * 1024;
    var at = start;
    var written = 0;
    while (at <= end) {
      final size = math.min(chunk, end - at + 1);
      final bytes = await _source.read(at, size);
      if (bytes.isEmpty) break;
      response.add(bytes);
      await response.flush();
      at += bytes.length;
      written += bytes.length;
    }
    bytesServed += written;
    if (written < length) {
      // A response closed short of its own Content-Length leaves the player
      // waiting for bytes that will never come: say so instead of hanging.
      lastNote = 'short response: $written of $length bytes';
    }
    await response.close();
  }

  /// The player page: one video, the app's own colours, Arabic messages.
  static const String _page = '''
<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<style>
  html,body{margin:0;height:100%;background:#000;overflow:hidden}
  video{position:fixed;inset:0;width:100%;height:100%;background:#000;object-fit:contain}
  #msg{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;
       color:#98989d;font:14px/1.6 system-ui,sans-serif;text-align:center;padding:24px}
</style>
</head>
<body>
<video id="v" controls playsinline autoplay preload="metadata"></video>
<div id="msg">جاري التحميل…</div>
<script>
  var v = document.getElementById('v');
  var msg = document.getElementById('msg');
  v.src = location.href.replace('/play/', '/v/');
  function say(t){ try{ console.log('[msplayer] '+t); }catch(e){} }
  v.addEventListener('loadstart', function(){ say('loadstart'); });
  v.addEventListener('loadedmetadata', function(){ say('loadedmetadata duration='+v.duration); });
  v.addEventListener('loadeddata', function(){ say('loadeddata'); msg.style.display = 'none'; });
  v.addEventListener('canplay', function(){ say('canplay'); });
  v.addEventListener('playing', function(){ say('playing'); msg.style.display = 'none'; });
  v.addEventListener('waiting', function(){ say('waiting at '+v.currentTime); msg.style.display = 'flex'; msg.textContent = 'جاري التحميل…'; });
  v.addEventListener('stalled', function(){ say('stalled'); });
  v.addEventListener('suspend', function(){ say('suspend rs='+v.readyState+' ns='+v.networkState); });
  v.addEventListener('error', function(){
    var c = v.error ? v.error.code : -1;
    var m = v.error ? v.error.message : '';
    say('error code='+c+' '+m);
    msg.style.display = 'flex';
    msg.textContent = 'مش قادر يشغّل الفيديو (كود '+c+'). جرّب تاني.';
  });
  say('src='+v.src);
  v.load();
</script>
</body>
</html>
''';
}
