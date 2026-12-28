import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/api.dart' show AEADParameters, KeyParameter;
import 'package:pointycastle/block/modes/gcm.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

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

Uint8List _openGcm(
    Uint8List key, Uint8List nonce, Uint8List sealed, Uint8List aad) {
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
  static Uint8List xor(
      Uint8List key, Uint8List iv, Uint8List input, int offset) {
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
      return AesCtr.xor(_key.key, header.iv,
          Uint8List.sublistView(memory, start, end), start);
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
  VideoServer._(this._server, this._source, this.token, this.watermark,
      this.markSize, this.resumeAt);

  final HttpServer _server;
  final MshvSource _source;
  final String token;

  /// The subscriber's own name, drawn across the lesson the whole time it
  /// plays. A copy of the video carries it too, which is the point.
  final String watermark;

  /// How big that name is drawn. The phone gets a smaller one; the desktop
  /// window keeps the size it had.
  final String markSize;

  /// The second this lesson opens on, from where it was left last time. Zero
  /// is the beginning: a lesson never opened, or one already watched to the
  /// end. The page seeks there itself on the metadata event, before the first
  /// frame is shown, so there is no jump to see.
  final int resumeAt;

  /// What the server actually did, so the player's failure screen can say
  /// whether the video was ever asked for and how many bytes left the socket.
  int requests = 0;
  int bytesServed = 0;
  String lastNote = '';

  int get port => _server.port;

  static VideoServer? _live;

  /// Serves [source] and returns the running server.
  static Future<VideoServer> start(MshvSource source,
      {String watermark = '',
      String markSize = '13px',
      int resumeAt = 0}) async {
    await stop();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final token = _randomToken();
    final live =
        VideoServer._(server, source, token, watermark, markSize, resumeAt);
    server.listen(live._handle);
    _live = live;
    return live;
  }

  Uri get pageUri => Uri.parse('http://127.0.0.1:${_server.port}/play/$token');

  Uri get streamUri => Uri.parse('http://127.0.0.1:${_server.port}/v/$token');

  /// The picture the video wears before its first frame: his own mark, so a
  /// lesson reads as a branded video instead of a black rectangle.
  Uri get posterUri =>
      Uri.parse('http://127.0.0.1:${_server.port}/poster/$token');

  /// The page this server hands the player. Test only, so the controls on it
  /// can be checked without a device.
  @visibleForTesting
  static String get pageHtml => _page;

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

  /// Nothing in the watermark is markup: it is his own name, shown as text.
  static String _escapeHtml(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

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
      } else if (path == '/poster/$token') {
        await _servePoster(request);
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
    request.response.write(_page
        .replaceAll('__WATERMARK__', _escapeHtml(watermark))
        .replaceAll('__MARKSIZE__', markSize)
        .replaceAll('__POSTER__', posterUri.toString())
        .replaceAll('__RESUME__', '$resumeAt'));
    await request.response.close();
  }

  /// The poster, read once from the app's own assets and kept for the session:
  /// it is one small picture and it never changes.
  static Uint8List? _posterBytes;

  Future<void> _servePoster(HttpRequest request) async {
    var bytes = _posterBytes;
    if (bytes == null) {
      final data = await rootBundle.load('assets/lesson_poster.png');
      bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      _posterBytes = bytes;
    }
    request.response.headers.contentType = ContentType('image', 'png');
    request.response.headers.set('Cache-Control', 'max-age=86400');
    request.response.contentLength = bytes.length;
    request.response.add(bytes);
    await request.response.close();
  }

  Future<void> _serveVideo(HttpRequest request) async {
    requests++;
    final total = _source.length;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    var start = 0;
    var end = total - 1;
    var partial = false;
    var openEnded = false;
    if (range != null && range.startsWith('bytes=')) {
      final spec = range.substring(6).split(',')[0].trim();
      final dash = spec.indexOf('-');
      if (dash >= 0) {
        final from = spec.substring(0, dash);
        final to = spec.substring(dash + 1);
        if (from.isNotEmpty) {
          start = int.tryParse(from) ?? 0;
          if (to.isNotEmpty) end = math.min(int.tryParse(to) ?? end, total - 1);
          if (to.isEmpty) openEnded = true;
        } else if (to.isNotEmpty) {
          // A suffix range: the last N bytes.
          final n = int.tryParse(to) ?? 0;
          start = math.max(0, total - n);
        }
        partial = true;
      }
      if (start > end || start >= total) {
        request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        request.response.headers
            .set(HttpHeaders.contentRangeHeader, 'bytes */$total');
        await request.response.close();
        return;
      }
    }

    // An open-ended range asks for everything to the end of the lesson. The
    // player only ever needs a window of it, and decrypting the rest for one
    // seek is what made the progress bar feel stuck: hand it eight megabytes
    // and let it ask for the next window when it wants one.
    const openWindow = 8 * 1024 * 1024;
    if (openEnded && end - start + 1 > openWindow) {
      end = start + openWindow - 1;
    }

    final length = end - start + 1;
    final response = request.response;
    response.statusCode = partial ? HttpStatus.partialContent : HttpStatus.ok;
    response.headers.contentType = ContentType('video', 'mp4');
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (partial) {
      response.headers
          .set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
    }
    response.contentLength = length;
    response.headers.set('Cache-Control', 'no-store');

    // Handed over in chunks so a two-hour lesson never sits in memory whole,
    // and so a player that stops reading does not keep us decrypting.
    // Small enough that decrypting one piece never holds the event loop long
    // enough to be seen, and a yield between pieces so the window keeps
    // drawing while a seek is being served.
    const chunk = 64 * 1024;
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
      await Future<void>.delayed(Duration.zero);
    }
    bytesServed += written;
    if (written < length) {
      // A response closed short of its own Content-Length leaves the player
      // waiting for bytes that will never come: say so instead of hanging.
      lastNote = 'short response: $written of $length bytes';
    }
    await response.close();
  }

  /// The player page: one video, the app's own controls, Arabic messages, and
  /// the subscriber's name drifting over the picture.
  ///
  /// The controls are drawn here, not by the browser. The browser's own video
  /// menu carries Download and Picture in picture, and speed sits three taps
  /// deep inside it; this page puts the speed buttons and the ten second jumps
  /// on the surface itself, with a seek bar that maps onto the element's own
  /// currentTime, so a jump is one range request to the loopback server.
  static const String _page = '''
<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<style>
  html,body{margin:0;height:100%;background:#000;overflow:hidden;
            font-family:system-ui,-apple-system,'Segoe UI',sans-serif;
            -webkit-tap-highlight-color:transparent;user-select:none}
  video{position:fixed;inset:0;width:100%;height:100%;background:#000;object-fit:contain}
  #msg{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;
       color:#98989d;font:14px/1.6 system-ui,sans-serif;text-align:center;padding:24px;
       pointer-events:none}
  #ui{position:fixed;left:0;right:0;bottom:0;padding:10px 12px 14px;
      background:linear-gradient(to top,rgba(0,0,0,.9),rgba(0,0,0,.55),rgba(0,0,0,0));
      transition:opacity .18s ease;opacity:1}
  #ui.hide{opacity:0;pointer-events:none}
  #row1{display:flex;align-items:center;gap:10px;margin-bottom:4px}
  #seek{-webkit-appearance:none;appearance:none;flex:1;height:20px;background:transparent;margin:0}
  #seek::-webkit-slider-runnable-track{height:4px;border-radius:2px;background:#48484a}
  #seek::-webkit-slider-thumb{-webkit-appearance:none;width:14px;height:14px;margin-top:-5px;
      border-radius:50%;background:#0A84FF;box-shadow:0 0 0 3px rgba(10,132,255,.25)}
  #time{color:#c7c7cc;font-size:11.5px;font-variant-numeric:tabular-nums;white-space:nowrap}
  #row2{display:flex;align-items:center;gap:7px;flex-wrap:wrap}
  .b{appearance:none;border:0;background:rgba(255,255,255,.12);color:#fff;
     height:34px;min-width:32px;padding:0 8px;border-radius:9px;font-size:13px;
     font-weight:700;display:inline-flex;align-items:center;justify-content:center;
     font-family:inherit}
  .b:active{background:rgba(255,255,255,.26)}
  #pp{background:#0A84FF}
  #rate{margin-inline-start:auto;margin-inline-end:2px;min-width:52px;
        font-variant-numeric:tabular-nums}
  /* The speeds are a list, not a row of buttons: on a phone seven of them in
     the bar took the whole line and left the rest of the controls squeezed. */
  #rates{position:fixed;z-index:6;bottom:58px;inset-inline-end:12px;display:none;
         flex-direction:column;gap:2px;padding:6px;border-radius:12px;
         background:rgba(28,28,30,.97);border:1px solid rgba(255,255,255,.14);
         box-shadow:0 10px 30px rgba(0,0,0,.45);min-width:78px}
  #rates.open{display:flex}
  #rates .sp{background:transparent;color:#e5e5ea;height:30px;min-width:66px;
             border-radius:8px;text-align:center;font-size:12.5px}
  #rates .sp:hover{background:rgba(255,255,255,.10)}
  #rates .sp.on{background:#0A84FF;color:#fff}
  .sp{background:rgba(255,255,255,.10);color:#d1d1d6;height:30px;min-width:36px;
      padding:0 4px;border-radius:8px;font-size:11.5px;font-weight:700;border:0;
      font-family:inherit}
  .sp.on{background:#0A84FF;color:#fff}
  /* His own name, crossing the lesson. It covers nothing and nothing covers
     it, and it keeps moving so a crop cannot take it out of the frame. It
     moves in one step every four seconds with a short transition: an endless
     animation on top of the video costs a compositor frame every frame. */
  #mark{position:fixed;z-index:4;pointer-events:none;left:0;top:0;
        color:rgba(48,209,88,.55);font-size:__MARKSIZE__;font-weight:700;
        letter-spacing:.5px;white-space:nowrap;
        text-shadow:0 1px 3px rgba(0,0,0,.55);
        transition:transform .7s ease;
        transform:translate(6vw,14vh)}
</style>
</head>
<body>
<video id="v" playsinline autoplay preload="metadata" poster="__POSTER__"></video>
<div id="msg">جاري التحميل…</div>
<div id="mark">__WATERMARK__</div>
<div id="rates" dir="ltr">
  <button class="sp on" data-rate="1">1×</button>
  <button class="sp" data-rate="1.25">1.25×</button>
  <button class="sp" data-rate="1.5">1.5×</button>
  <button class="sp" data-rate="2">2×</button>
  <button class="sp" data-rate="2.25">2.25×</button>
  <button class="sp" data-rate="2.5">2.5×</button>
  <button class="sp" data-rate="3">3×</button>
</div>
<div id="ui">
  <div id="row1">
    <input id="seek" type="range" min="0" max="1000" step="1" value="0">
    <span id="time" dir="ltr">0:00 / --:--</span>
  </div>
  <div id="row2">
    <button id="pp" class="b">▶</button>
    <button id="back" class="b" dir="ltr">-10</button>
    <button id="fwd" class="b" dir="ltr">+10</button>
    <button id="rate" class="b" dir="ltr">1×</button>
    <button id="fs" class="b">⛶</button>
  </div>
</div>
<script>
  var v = document.getElementById('v');
  // Where he stopped last time, put in by the app. Zero means the top.
  var resumeAt = __RESUME__;
  var msg = document.getElementById('msg');
  var ui = document.getElementById('ui');
  var seek = document.getElementById('seek');
  var time = document.getElementById('time');
  var pp = document.getElementById('pp');
  v.src = location.href.replace('/play/', '/v/');
  function say(t){ try{ console.log('[msplayer] '+t); }catch(e){} }
  // The app keeps the place: every five seconds while it plays, and at once
  // when he pauses or the lesson ends. A closed window loses nothing because
  // the last note is at most five seconds old.
  var lastTell = 0;
  function tellPos(now){
    var t = Date.now();
    if(!now && t - lastTell < 5000) return;
    lastTell = t;
    if(!isFinite(v.currentTime)) return;
    try {
      var b = (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)
        ? window.flutter_inappwebview : null;
      if(b){ b.callHandler('msPos', v.currentTime, isFinite(v.duration) ? v.duration : 0); }
    } catch(e) {}
  }
  function fmt(s){ if(!isFinite(s)||s<0) s=0; var m=Math.floor(s/60), sec=Math.floor(s%60);
    return m+':'+(sec<10?'0':'')+sec; }
  var dragging = false;
  function paint(){
    var d = v.duration, c = v.currentTime;
    time.textContent = fmt(c) + ' / ' + (isFinite(d) ? fmt(d) : '--:--');
    if(!dragging && isFinite(d) && d > 0){ seek.value = Math.round(c / d * 1000); }
    pp.textContent = v.paused ? '▶' : '❚❚';
  }
  var hideT = null;
  function show(){ ui.classList.remove('hide'); clearTimeout(hideT);
    if(!v.paused){ hideT = setTimeout(function(){ ui.classList.add('hide'); }, 3200); } }
  function jump(sec){ var d = v.duration, t = v.currentTime + sec;
    if(isFinite(d)) t = Math.min(d - 0.2, t);
    v.currentTime = Math.max(0, t); say('seek to ' + v.currentTime); show(); }
  v.addEventListener('loadstart', function(){ say('loadstart'); });
  v.addEventListener('loadedmetadata', function(){ say('loadedmetadata duration=' + v.duration); paint(); });
  v.addEventListener('loadeddata', function(){ say('loadeddata'); msg.style.display = 'none'; });
  v.addEventListener('canplay', function(){
    say('canplay');
    // Start by itself: the student chose this file and pressed Open, and a
    // second press on play is not part of what he asked for. A refusal is not
    // an error - the play button is right there.
    try { var pr = v.play(); if (pr && pr.catch) pr.catch(function(){}); } catch (e) {}
  });
  v.addEventListener('playing', function(){ say('playing'); msg.style.display = 'none'; paint(); show(); });
  v.addEventListener('pause', function(){ paint(); show(); tellPos(true); });
  v.addEventListener('ended', function(){ tellPos(true); });
  v.addEventListener('timeupdate', function(){ paint(); tellPos(false); });
  v.addEventListener('waiting', function(){ say('waiting at ' + v.currentTime); msg.style.display = 'flex'; msg.textContent = 'جاري التحميل…'; });
  v.addEventListener('stalled', function(){ say('stalled'); });
  v.addEventListener('suspend', function(){ say('suspend rs=' + v.readyState + ' ns=' + v.networkState); });
  v.addEventListener('error', function(){
    var c = v.error ? v.error.code : -1;
    var m = v.error ? v.error.message : '';
    say('error code=' + c + ' ' + m);
    msg.style.display = 'flex';
    msg.textContent = 'مش قادر يشغّل الفيديو (كود ' + c + '). جرّب تاني.';
  });
  seek.addEventListener('input', function(){
    dragging = true;
    var d = v.duration;
    if(isFinite(d) && d > 0){ time.textContent = fmt(seek.value / 1000 * d) + ' / ' + fmt(d); }
  });
  seek.addEventListener('change', function(){
    var d = v.duration;
    if(isFinite(d) && d > 0){ v.currentTime = seek.value / 1000 * d; say('seek to ' + v.currentTime); }
    dragging = false; show();
  });
  pp.addEventListener('click', function(){ if(v.paused){ v.play(); } else { v.pause(); } show(); });
  document.getElementById('back').addEventListener('click', function(){ jump(-10); });
  document.getElementById('fwd').addEventListener('click', function(){ jump(10); });
  // Fullscreen is the app's to give, not the browser's. On Windows the
  // webview has no fullscreen of its own - the plugin's native side has no
  // handler for it at all - so requestFullscreen() there does nothing at all.
  // The app is asked first, on both platforms, and it does the work the way
  // each one can: the window goes borderless on Windows, the system bars go on
  // a phone. The browser call is only the fallback when no app answers.
  function toggleFull(){
    var b = (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)
      ? window.flutter_inappwebview : null;
    if (b) {
      try {
        // The page keeps the state and the app echoes back what it did with
        // it. Reading document.fullscreenElement here was reading a window
        // that never enters DOM fullscreen, so every press asked for
        // fullscreen again and the second press could not leave.
        var want = !window.__msFullscreen;
        window.__msFullscreen = want;
        b.callHandler('msFullscreen', want);
        return true;
      } catch (e) {}
    }
    try {
      if(document.fullscreenElement){ document.exitFullscreen(); }
      else { var el = document.documentElement; if(el.requestFullscreen){ el.requestFullscreen(); } }
    } catch (e) {}
    return false;
  }
  document.getElementById('fs').addEventListener('click', function(){
    toggleFull();
    show();
  });
  // Esc leaves fullscreen. The webview holds the keyboard while a lesson
  // plays, so the page is where the key arrives - a handler in the app would
  // never see it.
  document.addEventListener('keydown', function(e){
    if((e.key === 'Escape' || e.key === 'Esc') && window.__msFullscreen){
      window.__msFullscreen = false;
      var b = (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)
        ? window.flutter_inappwebview : null;
      if(b){ try { b.callHandler('msFullscreen', false); } catch (err) {} }
      show();
    }
  });
  // The speed he picked lasts the whole session, not one lesson: this page is
  // built again for every file, so the app keeps the number and hands it back
  // in window.__msRate before this script runs.
  var RATES = [1, 1.25, 1.5, 2, 2.25, 2.5, 3];
  var rate = parseFloat(window.__msRate || '1');
  if (RATES.indexOf(rate) < 0) rate = 1;
  var rateBtn = document.getElementById('rate');
  var rateList = document.getElementById('rates');
  function paintRate(){
    var sps = document.querySelectorAll('.sp');
    for(var i = 0; i < sps.length; i++){
      var r = parseFloat(sps[i].getAttribute('data-rate'));
      sps[i].className = (r === rate) ? 'sp on' : 'sp';
    }
    // The bar carries the speed that is running, so he never has to open the
    // list to know what he is watching at.
    if(rateBtn){ rateBtn.textContent = rate + '×'; }
  }
  function closeRates(){ if(rateList){ rateList.classList.remove('open'); } }
  if(rateBtn){
    rateBtn.addEventListener('click', function(e){
      e.stopPropagation();
      if(!rateList) return;
      rateList.classList.toggle('open');
      // While the list is open the bar stays: the auto-hide would take the
      // button away under his finger.
      show();
      if(rateList.classList.contains('open')){ clearTimeout(hideT); }
    });
  }
  document.addEventListener('click', function(){ closeRates(); });
  if(rateList){ rateList.addEventListener('click', function(e){ e.stopPropagation(); }); }
  function setRate(r, tell){
    rate = r;
    // load() puts playbackRate back to defaultPlaybackRate, so both are set:
    // the next file opens on the same speed instead of jumping to 1x.
    v.defaultPlaybackRate = r;
    v.playbackRate = r;
    paintRate();
    if(tell){
      try {
        var b = (window.flutter_inappwebview && window.flutter_inappwebview.callHandler)
          ? window.flutter_inappwebview : null;
        if(b){ b.callHandler('msRate', r); }
      } catch(e) {}
    }
    say('rate ' + r);
  }
  var sps = document.querySelectorAll('.sp');
  for(var i = 0; i < sps.length; i++){
    sps[i].addEventListener('click', function(){
      setRate(parseFloat(this.getAttribute('data-rate')), true);
      closeRates();
      show();
    });
  }
  // A rate set before the first frame can be dropped by the element; setting
  // it again on the metadata event is what makes it stick on both platforms.
  v.addEventListener('loadedmetadata', function(){
    v.playbackRate = rate;
    // Carry on from where he stopped. A lesson already watched to its end
    // arrives here as zero, so it starts from the top by itself.
    if(resumeAt > 0 && isFinite(v.duration) && v.duration > resumeAt + 5){
      try { v.currentTime = resumeAt; say('resume at ' + resumeAt); } catch(e){}
    }
  });
  setRate(rate, false);
  v.addEventListener('click', function(){
    if(ui.classList.contains('hide')){ show(); } else { ui.classList.add('hide'); }
  });
  // The mark's six stops, one every four seconds. The same six the old
  // animation used, so it still crosses the whole frame and never sits still.
  var mark = document.getElementById('mark');
  var stops = [[6,14],[58,38],[12,64],[62,78],[8,34],[56,12]];
  var stopAt = 0;
  if(mark){
    setInterval(function(){
      stopAt = (stopAt + 1) % stops.length;
      mark.style.transform = 'translate(' + stops[stopAt][0] + 'vw,' +
                             stops[stopAt][1] + 'vh)';
    }, 4000);
  }
  say('src=' + v.src);
  v.load();
  paint();
</script>
</body>
</html>
''';
}
