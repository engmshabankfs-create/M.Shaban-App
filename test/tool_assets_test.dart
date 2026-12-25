import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/tool_webview.dart';

/// Every web tool is bundled under assets/tools/<id>/ and served from there.
/// If a file is missing from pubspec.yaml, or the folder is wrong, the page
/// 404s inside the app, so these checks run in CI before a build.
const List<String> tools = [
  'esp-pwa',
  'sprinkler',
  'hap-loads',
  'cooling-loads',
  'ai',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final id in tools) {
    test('$id: index.html is bundled', () async {
      final data = await rootBundle.load('assets/tools/$id/index.html');
      expect(data.lengthInBytes, greaterThan(500));
    });

    test('$id: every local file the page asks for is bundled', () async {
      final html = utf8.decode(
        (await rootBundle.load('assets/tools/$id/index.html'))
            .buffer
            .asUint8List(),
        allowMalformed: true,
      );
      final refs = <String>{};
      for (final m in RegExp(r'(?:src|href)="([^"#:]+)"').allMatches(html)) {
        final ref = m.group(1)!;
        if (ref.startsWith('data:') || ref.startsWith('//')) continue;
        if (ref.startsWith('../../') || ref.contains('://')) continue;
        // Template strings built at run time ("'+FILE+'"), not real files.
        if (ref.contains("'") || ref.contains('+')) continue;
        refs.add(ref.split('?').first);
      }
      for (final ref in refs) {
        await rootBundle.load('assets/tools/$id/$ref');
      }
    });
  }

  test('each tool loads from its own https asset host', () {
    expect(
      ToolWebViewPage.startUri('sprinkler').toString(),
      'https://sprinkler.appassets.androidplatform.net/index.html',
    );
    String? at(String id, String url) =>
        ToolWebViewPage.assetPathFor(id, Uri.parse(url));

    expect(
      at('sprinkler', 'https://sprinkler.appassets.androidplatform.net/'),
      'assets/tools/sprinkler/index.html',
    );
    expect(
      at(
        'sprinkler',
        'https://sprinkler.appassets.androidplatform.net/icons/icon-192.png?v=3',
      ),
      'assets/tools/sprinkler/icons/icon-192.png',
    );
    // A tool never answers for another tool's origin, and external links
    // (his own site, GitHub, ...) are left to the network.
    expect(
      at('sprinkler', 'https://ai.appassets.androidplatform.net/index.html'),
      isNull,
    );
    expect(at('sprinkler', 'https://github.com/'), isNull);
  });

  test('the pages behind the launchers are bundled too', () async {
    // esp-pwa/index.html is a launcher that redirects a phone to the mobile
    // page, so both of those pages must ship. cooling-loads has no such pair
    // any more: its old copies are 790-byte redirects to ./index.html on the
    // site, so the app carries the one page and nothing else.
    for (final f in [
      'esp-pwa/esp-mobile.html',
      'esp-pwa/esp.html',
    ]) {
      final data = await rootBundle.load('assets/tools/$f');
      expect(data.lengthInBytes, greaterThan(50000), reason: f);
    }
  });

  test('sprinkler index.html is the live calculator, not a placeholder', () async {
    // The page is fetched from his site at build time, so pinning an exact
    // digest broke the build every time the page was edited. What has to hold
    // is that the real calculator arrived: a big page, its own top bar, its
    // own markup, and not an error page.
    final file = File('assets/tools/sprinkler/index.html');
    final html = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    expect(html.length, greaterThan(50000));
    expect(html, contains('id="appbar"'));
    expect(html.toLowerCase(), contains('sprinkler'));
    expect(html.toLowerCase(), isNot(contains('404 not found')));
  });
}

String sha256Hex(List<int> bytes) {
  // Small dependency-free SHA-256 so the test needs no extra package.
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final msg = <int>[...bytes, 0x80];
  while (msg.length % 64 != 56) {
    msg.add(0);
  }
  final bitLen = bytes.length * 8;
  for (var i = 7; i >= 0; i--) {
    msg.add((bitLen >> (i * 8)) & 0xff);
  }
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  for (var off = 0; off < msg.length; off += 64) {
    final w = List<int>.filled(64, 0);
    for (var i = 0; i < 16; i++) {
      w[i] = (msg[off + i * 4] << 24) |
          (msg[off + i * 4 + 1] << 16) |
          (msg[off + i * 4 + 2] << 8) |
          msg[off + i * 4 + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }
  return h.map((x) => x.toRadixString(16).padLeft(8, '0')).join();
}
