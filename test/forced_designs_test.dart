// Four designs for the forced-update screen, drawn with the app's own colours
// and font so they can be judged as they would look.
//
//   SHOTS=/some/dir flutter test test/forced_designs_test.dart
//
// Each image carries the same screen four times: Arabic light, English light,
// Arabic dark, English dark.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/theme.dart';

final GlobalKey _key = GlobalKey();

Future<void> _fonts() async {
  final arabic = File('assets/SFArabic-Semibold.ttf');
  if (arabic.existsSync()) {
    final bytes = await arabic.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final path in <String>[
    if (root != null)
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '/tmp/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ]) {
    final icons = File(path);
    if (icons.existsSync()) {
      final bytes = await icons.readAsBytes();
      final l = FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
      break;
    }
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOTS'] ?? 'test/shots';
  final boundary =
      _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1.5));
  final bytes = await tester
      .runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
  Directory(dir).createSync(recursive: true);
  File('$dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

class _W {
  const _W(this.ar);
  final bool ar;
  String get title => ar ? 'لازم تحدّث التطبيق' : 'Update the app';
  String get body => ar
      ? 'نزّل النسخة الجديدة عشان تكمّل. التطبيق مش هيفتح غير بعد ما التحديث يخلص.'
      : 'Download the new version to carry on. The app will not open until the update is done.';
  String get nowLabel => ar ? 'النسخة اللي عندك' : 'Your version';
  String get neededLabel => ar ? 'المطلوب' : 'Needed';
  String get button => ar ? 'تحديث' : 'Update';
  String get lock => ar
      ? 'مفيش خروج من هنا غير بعد التحديث'
      : 'The only way past this screen is the update';
  String get eyebrow => ar ? 'تحديث مطلوب' : 'Required update';
  String get now => '1.3.45';
  String get needed => '1.3.46';
}

Widget _panel(
    bool ar, bool dark, Widget Function(_W w, AppColors c, bool dark) build) {
  return SizedBox(
    width: 390,
    height: 844,
    child: Theme(
      data: ThemeData(
        brightness: dark ? Brightness.dark : Brightness.light,
        fontFamily: 'SFArabic',
      ),
      child: Directionality(
        textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
        child: Material(
          color: Colors.transparent,
          child: Builder(
              builder: (context) => build(_W(ar), AppColors(dark), dark)),
        ),
      ),
    ),
  );
}

Widget _button(_W w, {double height = 50}) => SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: kBlue,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            w.button,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );

Widget _versions(_W w, AppColors c,
    {bool boxed = true, bool big = false}) {
  final rows = Column(
    children: [
      Row(
        children: [
          Text(w.nowLabel,
              style: TextStyle(fontSize: 12.5, color: c.secondary)),
          const Spacer(),
          Text(w.now,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: c.text)),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Text(w.neededLabel,
              style: TextStyle(fontSize: 12.5, color: c.secondary)),
          const Spacer(),
          Text(w.needed,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w800, color: kBlue)),
        ],
      ),
    ],
  );
  if (!boxed) return rows;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: c.card,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: c.separator),
    ),
    child: rows,
  );
}

// ---------------------------------------------------------------- design 1
Widget _design1(_W w, AppColors c, bool dark) => Container(
      color: c.page,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: kBlue.withValues(alpha: dark ? 0.18 : 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.system_update_rounded,
                      size: 40, color: kBlue),
                ),
              ),
              const SizedBox(height: 22),
              Text(w.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: c.text)),
              const SizedBox(height: 10),
              Text(w.body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, height: 1.7, color: c.secondary)),
              const SizedBox(height: 20),
              _versions(w, c),
              const SizedBox(height: 22),
              _button(w),
            ],
          ),
        ),
      ),
    );

// ---------------------------------------------------------------- design 2
Widget _design2(_W w, AppColors c, bool dark) => Container(
      color: c.page,
      child: Column(
        children: [
          Container(
            height: 168,
            width: double.infinity,
            decoration: const BoxDecoration(gradient: kHeaderGradient),
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.system_update_rounded,
                        color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 10),
                  const Text('M.SHABAN',
                      style: TextStyle(
                          fontSize: 15,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ],
              ),
            ),
          ),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -26),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                      decoration: BoxDecoration(
                        color: c.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: c.separator),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(w.title,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: c.text)),
                          const SizedBox(height: 8),
                          Text(w.body,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.7,
                                  color: c.secondary)),
                          const SizedBox(height: 18),
                          _versions(w, c, boxed: false),
                          const SizedBox(height: 18),
                          _button(w, height: 48),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 14, color: c.secondary),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(w.lock,
                              style: TextStyle(
                                  fontSize: 11.5, color: c.secondary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

// ---------------------------------------------------------------- design 3
Widget _design3(_W w, AppColors c, bool dark) => Container(
      color: c.page,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(w.eyebrow.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 2.4,
                      fontWeight: FontWeight.w700,
                      color: c.secondary)),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(w.now,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: c.secondary.withValues(alpha: 0.8))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Icon(
                      w.ar ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                      textDirection: TextDirection.ltr,
                      size: 22,
                      color: c.secondary,
                    ),
                  ),
                  Text(w.needed,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: kBlue)),
                ],
              ),
              const SizedBox(height: 26),
              Text(w.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: c.text)),
              const SizedBox(height: 10),
              Text(w.body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12.5, height: 1.8, color: c.secondary)),
              const SizedBox(height: 26),
              _button(w),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 13, color: c.secondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(w.lock,
                        style: TextStyle(fontSize: 11, color: c.secondary)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

// ---------------------------------------------------------------- design 4
Widget _fakeHome(AppColors c) => Column(
      children: [
        Container(
          height: 190,
          decoration: const BoxDecoration(gradient: kHeaderGradient),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              children: [
                for (var i = 0; i < 4; i++) ...[
                  Container(
                    height: 78,
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.separator),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
      ],
    );

Widget _design4(_W w, AppColors c, bool dark) => Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: c.page, child: _fakeHome(c))),
        Positioned.fill(
          child: ColoredBox(
              color: Colors.black.withValues(alpha: dark ? 0.62 : 0.42)),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        color: kBlue.withValues(alpha: dark ? 0.20 : 0.10),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(Icons.system_update_rounded,
                          size: 30, color: kBlue),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(w.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: c.text)),
                  const SizedBox(height: 8),
                  Text(w.body,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5, height: 1.7, color: c.secondary)),
                  const SizedBox(height: 16),
                  _versions(w, c, boxed: false),
                  const SizedBox(height: 18),
                  _button(w, height: 48),
                ],
              ),
            ),
          ),
        ),
      ],
    );

Widget _cell(String label, Widget child, AppColors c) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: const TextStyle(
                fontFamily: 'SFArabic',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: kSecondary)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: child,
        ),
      ],
    );

Widget _canvas(String title, Widget Function(_W w, AppColors c, bool dark) build) {
  const light = AppColors(false);
  return Container(
    color: const Color(0xFFE7E7EC),
    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title,
            style: const TextStyle(
                fontFamily: 'SFArabic',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Color(0xFF33333A))),
        const SizedBox(height: 16),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cell('عربي — فاتح', _panel(true, false, build), light),
            const SizedBox(width: 22),
            _cell('English — light', _panel(false, false, build), light),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _cell('عربي — غامق', _panel(true, true, build), light),
            const SizedBox(width: 22),
            _cell('English — dark', _panel(false, true, build), light),
          ],
        ),
      ],
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('four designs for the forced update', (tester) async {
    tester.view.physicalSize = const Size(880, 1830);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(_fonts);

    final designs = <String, (String, Widget Function(_W, AppColors, bool))>{
      'design-1': ('١ — المركزي البسيط', _design1),
      'design-2': ('٢ — بهوية هيدر التطبيق', _design2),
      'design-3': ('٣ — الأرقام الكبيرة', _design3),
      'design-4': ('٤ — بطاقة فوق التطبيق', _design4),
    };

    for (final entry in designs.entries) {
      await tester.pumpWidget(RepaintBoundary(
        key: _key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'SFArabic'),
          home: SingleChildScrollView(
            child: _canvas(entry.value.$1, entry.value.$2),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _shot(tester, entry.key);
    }
  });
}
