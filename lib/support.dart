import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'diagnostics.dart';
import 'update_check.dart' show kAppVersion;

/// His number, exactly as he wrote it, and the same number in the form a
/// WhatsApp link needs. The visible text is always the first one.
const String kSupportPhone = '01094517814';
const String kSupportPhoneIntl = '201094517814';

/// The one file a person can send when something goes wrong.
///
/// The app already writes what is needed beside itself: the startup
/// diagnostics, what the Windows runner saw before Flutter started, and the
/// crash log. This gathers them into one place, adds a page that says what
/// they are and where to send them, and on Windows packs the lot into a single
/// zip. On Android the files themselves go to the share sheet - no zip, no
/// server, nothing to maintain.
class SupportReport {
  static const String _folder = 'support';

  /// Where the report is built. Beside the diagnostics on Windows; the app's
  /// own temp folder on Android, which needs no permission.
  static Directory? _dir() {
    final base = Diagnostics.directory();
    if (base != null) return Directory('${base.path}\\$_folder');
    if (Platform.isAndroid) return Directory('${Directory.systemTemp.path}/$_folder');
    return null;
  }

  /// Builds the report and returns the files to send: a single zip on Windows,
  /// the files themselves elsewhere.
  static Future<List<File>> build() async {
    final dir = _dir();
    if (dir == null) return const [];
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      dir.createSync(recursive: true);

      final out = <File>[];
      final source = Diagnostics.directory();
      if (source != null) {
        for (final name in const [
          'diag.txt',
          'window-diag.txt',
          'crash.txt',
          'first-frame.png',
        ]) {
          final f = File('${source.path}\\$name');
          if (f.existsSync()) {
            final copy = File('${dir.path}\\$name');
            f.copySync(copy.path);
            out.add(copy);
          }
        }
      }

      final readme = File('${dir.path}\\README.txt');
      readme.writeAsStringSync(_readmeText(), flush: true);
      out.add(readme);

      if (Platform.isWindows) {
        final zip = File('${dir.path}\\mshaban-report-$kAppVersion.zip');
        if (zip.existsSync()) zip.deleteSync();
        final ok = await _zip(dir.path, zip.path);
        if (ok && zip.existsSync()) return [zip];
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String _readmeText() {
    final facts = StringBuffer()
      ..writeln('M.Shaban - report')
      ..writeln('version: $kAppVersion')
      ..writeln('platform: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}')
      ..writeln('written: ${DateTime.now().toIso8601String()}')
      ..writeln()
      ..writeln('Send this file on WhatsApp to $kSupportPhone')
      ..writeln('https://wa.me/$kSupportPhoneIntl')
      ..writeln();
    for (final entry in Diagnostics.window.entries) {
      facts.writeln('${entry.key}: ${entry.value}');
    }
    return facts.toString();
  }

  /// Windows has Compress-Archive; using it keeps the app free of an archiver
  /// library for one button.
  static Future<bool> _zip(String folder, String target) async {
    try {
      final result = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Compress-Archive -Path "${folder}\\*" -DestinationPath "$target" -Force',
      ]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Hands the report to whatever the person uses to send files.
  static Future<void> share(BuildContext context) async {
    final files = await build();
    if (files.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تجهيز الملف')),
        );
      }
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: files.map((f) => XFile(f.path)).toList(),
          text: 'ملف مشكلة تطبيق M.Shaban - ابعتُه على $kSupportPhone',
        ),
      );
    } catch (_) {
      // Nothing to do: the file is still on disk.
    }
  }

  /// Opens his WhatsApp chat, so the person can send the file there.
  static Future<void> openWhatsApp() async {
    final uri = Uri.parse('https://wa.me/$kSupportPhoneIntl');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}
