// Three smaller cards for the home screen, rendered from real widgets.
//
//    flutter test test/section_card_designs_test.dart
//
// He said the cards are too wide and wants more of them in a row on a
// Windows window. These are proposals only: nothing here is wired into the
// home page. Each design is drawn on the same canvas so the comparison is
// fair, and each is a different idea rather than the same card recoloured.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m_shaban_app/main.dart';
import 'package:m_shaban_app/theme.dart';
import 'package:m_shaban_app/tools_data.dart';

Future<void> _fonts() async {
  // The Material icon font, or every icon renders as an empty box.
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await loader.load();
  }
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
}

final Map<String, Uint8List> _photoCache = {};

Uint8List _photo(String path) =>
    _photoCache.putIfAbsent(path, () => File(path).readAsBytesSync());

AppState _state() {
  final state = AppState();
  state.ready = true;
  state.onboarded = true;
  state.ar = true;
  state.dark = false;
  return state;
}

class _CardA extends StatelessWidget {
  const _CardA(this.tool, this.c);
  final ToolInfo tool;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 46,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(_photo(tool.photo), fit: BoxFit.cover),
                  PositionedDirectional(
                    end: 4,
                    top: 4,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.star_outline_rounded,
                          size: 12, color: Color(0xFF9A9A9F)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(tool.ar,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontFamily: 'SFArabic',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            color: kNavy)),
                    Text(tool.subAr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontFamily: 'SFArabic',
                            fontSize: 8,
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                            color: c.secondary)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardB extends StatelessWidget {
  const _CardB(this.tool, this.c);
  final ToolInfo tool;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 10, 8),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Image.memory(_photo(tool.photo), fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(tool.ar,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: 'SFArabic',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        color: kNavy)),
                Text(tool.subAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'SFArabic',
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                        height: 1.15,
                        color: c.secondary)),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.star_outline_rounded, size: 15, color: c.secondary),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_left_rounded, size: 17, color: kBlue),
        ],
      ),
    );
  }
}

class _CardC extends StatelessWidget {
  const _CardC(this.tool, this.c);
  final ToolInfo tool;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tool.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(tool.icon, size: 18, color: tool.color),
          ),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(tool.ar,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontFamily: 'SFArabic',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: kNavy)),
          ),
          Text(tool.subAr,
              maxLines: 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: 'SFArabic',
                  fontSize: 8,
                  fontWeight: FontWeight.w500,
                  height: 1.1,
                  color: c.secondary)),
        ],
      ),
    );
  }
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget Function(ToolInfo, AppColors) builder, {
  required int columns,
  required double extent,
}) async {
  tester.view.physicalSize = const Size(1100, 300);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.runAsync(_fonts);
  final c = AppColors(false);
  final cards = kCards.take(columns * 2).toList();
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: AppScope(
        state: _state(),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            color: c.page,
            padding: const EdgeInsets.all(16),
            child: GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: extent,
              ),
              itemCount: cards.length,
              itemBuilder: (_, i) => builder(cards[i], c),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 250));
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 350)));
  await tester.pump(const Duration(milliseconds: 100));
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('design A', (t) async {
    await _shot(t, 'design-a', (tool, c) => _CardA(tool, c),
        columns: 5, extent: 96);
  });
  testWidgets('design B', (t) async {
    await _shot(t, 'design-b', (tool, c) => _CardB(tool, c),
        columns: 5, extent: 62);
  });
  testWidgets('design C', (t) async {
    await _shot(t, 'design-c', (tool, c) => _CardC(tool, c),
        columns: 7, extent: 86);
  });
}
