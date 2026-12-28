// Ten smaller cards for the home screen, all with the picture showing.
//
//    flutter test test/section_card_ten_test.dart
//
// He turned down the first three and asked for ten that differ in idea, not
// in colour, with the picture visible in every one. Proposals only: nothing
// here is wired into the home page. All ten are drawn on the same 1100x300
// canvas, so the comparison is fair.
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

final Map<String, Uint8List> _photos = {};
Uint8List _photo(String path) =>
    _photos.putIfAbsent(path, () => File(path).readAsBytesSync());

Future<void> _fonts() async {
  final icons = File(
      '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer)));
    await l.load();
  }
  for (final f in const [
    'assets/SFArabic-Semibold.ttf',
    'assets/SFArabic-Regular.ttf'
  ]) {
    final file = File(f);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    for (final family in const ['SFArabic', 'Roboto']) {
      final l = FontLoader(family)
        ..addFont(Future.value(ByteData.view(bytes.buffer)));
      await l.load();
    }
  }
}

AppState _state() {
  final s = AppState();
  s.ready = true;
  s.onboarded = true;
  s.ar = true;
  s.dark = false;
  return s;
}

Widget _shell(AppColors c, {required Widget child, double radius = 12}) =>
    Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    );

Text _name(ToolInfo t, {double size = 11, Color color = kNavy, TextAlign? align}) =>
    Text(t.ar,
        maxLines: 1,
        textAlign: align,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontFamily: 'SFArabic',
            fontSize: size,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: color));

Text _sub(ToolInfo t, AppColors c,
        {double size = 8.5, TextAlign? align}) =>
    Text(t.subAr,
        maxLines: 1,
        textAlign: align,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontFamily: 'SFArabic',
            fontSize: size,
            fontWeight: FontWeight.w500,
            height: 1.15,
            color: c.secondary));

// 1 — cover on top, name and line under it, smallest of the cover family.
Widget card1(ToolInfo t, AppColors c) => _shell(c,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 44, child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [_name(t, size: 10.5), _sub(t, c, size: 8)],
          ),
        ),
      ),
    ]));

// 2 — a row: square picture, name beside it, chevron closing the row.
Widget card2(ToolInfo t, AppColors c) => _shell(c,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(7, 7, 8, 7),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
              width: 36,
              height: 36,
              child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_name(t, size: 11), _sub(t, c, size: 8.5)],
          ),
        ),
        const Icon(Icons.chevron_left_rounded, size: 16, color: kBlue),
      ]),
    ));

// 3 — the picture is a tall block on the leading edge, text fills the rest.
Widget card3(ToolInfo t, AppColors c) => _shell(c,
    child: Row(children: [
      SizedBox(width: 54, child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
      Expanded(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_name(t, size: 11), _sub(t, c, size: 8.5)],
          ),
        ),
      ),
    ]));

// 4 — text on top, the picture runs as a band along the bottom.
Widget card4(ToolInfo t, AppColors c) => _shell(c,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [_name(t, size: 10.5), _sub(t, c, size: 8)],
          ),
        ),
      ),
      SizedBox(height: 34, child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
    ]));

// 5 — the picture fills the card and the name sits on it in a dark band.
Widget card5(ToolInfo t, AppColors c) => _shell(c,
    child: Stack(fit: StackFit.expand, children: [
      Image.memory(_photo(t.photo), fit: BoxFit.cover),
      PositionedDirectional(
        start: 0,
        end: 0,
        bottom: 0,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 5),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xCC0B2D5B)],
            ),
          ),
          child: _name(t, size: 10.5, color: Colors.white),
        ),
      ),
    ]));

// 6 — a round picture at the top with the two lines under it, centred.
Widget card6(ToolInfo t, AppColors c) => _shell(c,
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      ClipOval(
        child: SizedBox(
            width: 34,
            height: 34,
            child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
      ),
      const SizedBox(height: 4),
      _name(t, size: 10, align: TextAlign.center),
      _sub(t, c, size: 7.5, align: TextAlign.center),
    ]));

// 7 — split in half: picture one side, the two lines the other.
Widget card7(ToolInfo t, AppColors c) => _shell(c,
    child: Row(children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 6, 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_name(t, size: 10.5), _sub(t, c, size: 8)],
          ),
        ),
      ),
      Expanded(
          child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
    ]));

// 8 — the name is written on the picture itself, nothing under it.
Widget card8(ToolInfo t, AppColors c) => _shell(c,
    child: Stack(fit: StackFit.expand, children: [
      Image.memory(_photo(t.photo), fit: BoxFit.cover),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(6),
          ),
          child: _name(t, size: 10),
        ),
      ),
    ]));

// 9 — a picture badge, the name, and a small "open" pill at the end.
Widget card9(ToolInfo t, AppColors c) => _shell(c,
    child: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 8, 6),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
              width: 30,
              height: 30,
              child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
        ),
        const SizedBox(width: 7),
        Expanded(
            child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_name(t, size: 10.5), _sub(t, c, size: 8)],
        )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: kBlue.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text('فتح',
              style: TextStyle(
                  fontFamily: 'SFArabic',
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  color: kBlue)),
        ),
      ]),
    ));

// 10 — picture with a coloured edge, name and line under it, star on top.
Widget card10(ToolInfo t, AppColors c) => _shell(c,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Stack(children: [
        SizedBox(
            height: 40, child: Image.memory(_photo(t.photo), fit: BoxFit.cover)),
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          child: Container(width: 3, color: kBlue),
        ),
      ]),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [_name(t, size: 10.5), _sub(t, c, size: 8)],
              ),
            ),
            Icon(Icons.star_outline_rounded, size: 13, color: c.secondary),
          ]),
        ),
      ),
    ]));

Future<void> _shot(WidgetTester tester, int n,
    Widget Function(ToolInfo, AppColors) builder,
    {required int columns, required double extent}) async {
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
  await tester.pump(const Duration(milliseconds: 200));
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)));
  await tester.pump(const Duration(milliseconds: 80));
  final b = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final img = await tester.runAsync(() => b.toImage(pixelRatio: 2));
  final data =
      await tester.runAsync(() => img!.toByteData(format: ui.ImageByteFormat.png));
  final dir = Directory('test/shots')..createSync(recursive: true);
  File('${dir.path}/card-$n.png').writeAsBytesSync(data!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final designs = <int, (Widget Function(ToolInfo, AppColors), int, double)>{
    1: (card1, 5, 90),
    2: (card2, 5, 58),
    3: (card3, 5, 66),
    4: (card4, 5, 86),
    5: (card5, 5, 74),
    6: (card6, 6, 82),
    7: (card7, 5, 68),
    8: (card8, 5, 64),
    9: (card9, 5, 52),
    10: (card10, 5, 84),
  };
  designs.forEach((n, d) {
    testWidgets('card $n', (t) async {
      await _shot(t, n, d.$1, columns: d.$2, extent: d.$3);
    });
  });
}
