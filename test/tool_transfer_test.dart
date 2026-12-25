// What the app says after a file leaves a tool page. Every case here is one a
// student can hit: a save that worked, a sheet he closed, a device that cannot
// take the file, a server that refused, a connection that dropped, a file past
// the cap, and the temporary folder that must not fill up.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:m_shaban_app/strings.dart';
import 'package:m_shaban_app/tool_transfer.dart';

HttpServer? _server;

Future<void> _serve(int status, List<int> body, {int? declared}) async {
  await _server?.close(force: true);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  _server = server;
  server.listen((request) async {
    request.response.statusCode = status;
    if (declared != null) request.response.contentLength = declared;
    if (body.isNotEmpty) request.response.add(body);
    await request.response.close();
  });
}

String _url() => 'http://127.0.0.1:${_server!.port}/file.pdf';

Directory get _tempDir =>
    Directory('${Directory.systemTemp.path}/mshaban-tools');

void main() {
  const ar = S(true);
  const en = S(false);

  setUp(() {
    ToolTransfer.maxDownloadBytes = 200 * 1024 * 1024;
    ToolTransfer.shareOverride = null;
    if (_tempDir.existsSync()) _tempDir.deleteSync(recursive: true);
  });

  tearDownAll(() async {
    await _server?.close(force: true);
    ToolTransfer.shareOverride = null;
    ToolTransfer.maxDownloadBytes = 200 * 1024 * 1024;
  });

  test('a code from the page always becomes a sentence, never silence', () {
    expect(ToolTransfer.noteMessage('printTimeout', ar), ar.printTimeout);
    expect(ToolTransfer.noteMessage('printFailed', ar), ar.printFailed);
    expect(ToolTransfer.noteMessage('saveFailed', ar), ar.fileFailed);
    // An unknown code says nothing rather than something wrong.
    expect(ToolTransfer.noteMessage('nonsense', ar), isNull);
    for (final s in <S>[ar, en]) {
      for (final code in <String>['printTimeout', 'printFailed', 'saveFailed']) {
        expect(ToolTransfer.noteMessage(code, s), isNotEmpty);
      }
    }
  });

  test('the page keeps its own download when the app cannot take the file', () {
    final shim = ToolTransfer.userScript().source;
    // The one rule this whole file exists for: a blob is taken away from the
    // page only when a bridge is there to receive it.
    expect(shim, contains('if (!bridge()) return false;'));
    expect(shim, contains('nativeDownload'));
    // Windows prints through WebView2, so the page's print is left alone.
    final windows = ToolTransfer.userScript(interceptPrint: false).source;
    expect(windows, startsWith('window.__msNoPrint = true;'));
  });

  group('saving on Windows', () {
    late File file;
    setUp(() {
      final dir = Directory('${Directory.systemTemp.path}/mshaban-save-test')
        ..createSync(recursive: true);
      file = File('${dir.path}/plan.xlsx')
        ..writeAsBytesSync(List<int>.filled(1024, 7));
    });
    tearDown(() {
      final dir = Directory('${Directory.systemTemp.path}/mshaban-save-test');
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('the dialog decides where the file goes', () async {
      final said = <String>[];
      var copied = false;
      await ToolTransfer.saveOnWindows(file, 'plan.xlsx',
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          s: ar, onMessage: said.add, dialog: (name, bytes, mime, title) async {
        expect(name, 'plan.xlsx');
        expect(bytes.length, 1024);
        expect(title, ar.saveDialogTitle);
        return Uri.file('/home/mo/Desktop/plan.xlsx');
      }, downloads: (name, source) async {
        copied = true;
        return null;
      });
      expect(copied, isFalse, reason: 'a chosen folder is the only save');
      expect(said.single, '${ar.fileSavedTo}\n/home/mo/Desktop/plan.xlsx');
    });

    test('a dialog he closed saves nothing and copies nothing', () async {
      final said = <String>[];
      var copied = false;
      await ToolTransfer.saveOnWindows(file, 'plan.xlsx', '',
          s: ar, onMessage: said.add,
          dialog: (name, bytes, mime, title) async => null,
          downloads: (name, source) async {
        copied = true;
        return null;
      });
      expect(copied, isFalse);
      expect(said.single, ar.fileNotSaved);
    });

    test('a dialog that cannot open falls back to Downloads', () async {
      final said = <String>[];
      await ToolTransfer.saveOnWindows(file, 'plan.xlsx', '',
          s: ar, onMessage: said.add,
          dialog: (name, bytes, mime, title) async =>
              throw UnsupportedError('no dialog here'),
          downloads: (name, source) async => file);
      expect(said.single, '${ar.fileSaved}\n${file.path}');
    });

    test('when Downloads refuses too, the message names the real folder',
        () async {
      final said = <String>[];
      await ToolTransfer.saveOnWindows(file, 'plan.xlsx', '',
          s: ar, onMessage: said.add,
          dialog: (name, bytes, mime, title) async =>
              throw UnsupportedError('no dialog here'),
          downloads: (name, source) async => null);
      expect(said.single, '${ar.fileNotInDownloads}\n${file.path}');
      expect(said.single, contains(file.path));
    });
  });

  test('only a real success may say the file was saved', () {
    expect(ToolTransfer.shareMessage(ShareResultStatus.success, ar),
        ar.fileSaved);
    expect(ToolTransfer.shareMessage(ShareResultStatus.dismissed, ar),
        ar.fileNotSaved);
    expect(ToolTransfer.shareMessage(ShareResultStatus.unavailable, ar),
        ar.fileShareUnknown);
    // None of the other two reads as a save, in either language.
    for (final s in <S>[ar, en]) {
      expect(ToolTransfer.shareMessage(ShareResultStatus.dismissed, s),
          isNot(s.fileSaved));
      expect(ToolTransfer.shareMessage(ShareResultStatus.unavailable, s),
          isNot(s.fileSaved));
    }
  });

  test('a download lands on the disk byte for byte, and says so', () async {
    final body = List<int>.generate(64 * 1024, (i) => i % 251);
    await _serve(200, body);
    ToolTransfer.shareOverride = (file, name, mime) async {
      expect(file.existsSync(), isTrue, reason: 'the file is written first');
      expect(file.readAsBytesSync(), body);
      return const ShareResult('ok', ShareResultStatus.success);
    };
    final said = <String>[];
    await ToolTransfer.downloadUrl(_url(),
        suggested: 'plan.pdf', mime: 'application/pdf', s: ar,
        onMessage: said.add);
    expect(said.last, ar.fileSaved);
    // The file stays: the app it was handed to may still be reading it, and
    // the sweep is what clears it an hour later.
    expect(_tempDir.listSync().length, 1);
  });

  test('a sheet he closed is not a save', () async {
    await _serve(200, <int>[1, 2, 3]);
    ToolTransfer.shareOverride = (file, name, mime) async =>
        const ShareResult('', ShareResultStatus.dismissed);
    final said = <String>[];
    await ToolTransfer.downloadUrl(_url(), s: ar, onMessage: said.add);
    expect(said.last, ar.fileNotSaved);
    expect(said, isNot(contains(ar.fileSaved)));
  });

  test('a device that cannot take the file says that', () async {
    await _serve(200, <int>[1, 2, 3]);
    ToolTransfer.shareOverride = (file, name, mime) async =>
        throw const ProcessException('share', <String>[]);
    final said = <String>[];
    await ToolTransfer.downloadUrl(_url(), s: ar, onMessage: said.add);
    expect(said.last, ar.fileNoApp);
  });

  test('a server that refused is not a network problem', () async {
    await _serve(404, <int>[]);
    final said = <String>[];
    await ToolTransfer.downloadUrl(_url(), s: ar, onMessage: said.add);
    expect(said.last, ar.fileServerFailed(404));
    expect(said.last, contains('404'));
    expect(said.last, isNot(ar.fileNetworkFailed));
  });

  test('a connection that dropped says so', () async {
    await _serve(200, <int>[1]);
    final port = _server!.port;
    await _server!.close(force: true);
    final said = <String>[];
    await ToolTransfer.downloadUrl('http://127.0.0.1:$port/file.pdf',
        s: ar, onMessage: said.add);
    expect(said.last, ar.fileNetworkFailed);
  });

  test('a file past the cap is refused, by header or by size', () async {
    ToolTransfer.maxDownloadBytes = 100;
    // The server says up front how big it is.
    await _serve(200, List<int>.filled(200, 7), declared: 200);
    var said = <String>[];
    await ToolTransfer.downloadUrl(_url(), s: ar, onMessage: said.add);
    expect(said.last, ar.fileTooBig);

    // The server does not say, and the stream passes the cap: it stops there.
    await _serve(200, List<int>.filled(200, 7));
    said = <String>[];
    await ToolTransfer.downloadUrl(_url(), s: ar, onMessage: said.add);
    expect(said.last, ar.fileTooBig);
    expect(_tempDir.existsSync() ? _tempDir.listSync() : const <File>[], isEmpty,
        reason: 'a refused file leaves nothing behind');
  });

  test('the temporary folder is swept, and nothing in use is touched',
      () async {
    _tempDir.createSync(recursive: true);
    final old = File('${_tempDir.path}/old.pdf')..writeAsBytesSync(<int>[1]);
    final fresh = File('${_tempDir.path}/fresh.pdf')..writeAsBytesSync(<int>[2]);
    old.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 3)));
    await ToolTransfer.sweepToolTemp();
    expect(old.existsSync(), isFalse);
    expect(fresh.existsSync(), isTrue);
  });
}
