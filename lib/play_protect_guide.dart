import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The two screens Android shows before it installs an app it did not come from
/// Play: the warning, then the way through it. The update downloads first, then
/// this guide opens before the installer, so he already knows the two taps he is
/// about to make on Google's screen. Nothing opens until he taps OK.
///
/// The pictures are his own screenshots, with the tap point ringed in red.
Future<bool> showPlayProtectGuide(
  BuildContext context, {
  required bool ar,
}) async {
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlayProtectGuide(ar: ar),
  );
  return done == true;
}

class _PlayProtectGuide extends StatefulWidget {
  const _PlayProtectGuide({required this.ar});

  final bool ar;

  @override
  State<_PlayProtectGuide> createState() => _PlayProtectGuideState();
}

class _PlayProtectGuideState extends State<_PlayProtectGuide> {
  final PageController _pages = PageController();
  int _at = 0;

  static const List<String> _images = <String>[
    'assets/playprotect_step1.jpg',
    'assets/playprotect_step2.jpg',
  ];

  String get _title => widget.ar
      ? 'قبل التثبيت: خطوتان في شاشة جوجل'
      : 'Before it installs: two steps on Google\u2019s screen';

  List<String> get _captions => widget.ar
      ? <String>[
          '١. اضغط «مزيد من التفاصيل»',
          '٢. اضغط «التثبيت بدون فحص»',
        ]
      : <String>[
          '1. Tap "More details"',
          '2. Tap "Install without scanning"',
        ];

  String get _next => widget.ar ? 'التالي' : 'Next';
  String get _ok => widget.ar ? 'حسنًا، فهمت' : 'OK, got it';

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors(dark);
    final last = _at == _images.length - 1;
    // The picture takes the room the phone has, the words and the button keep
    // their own height, and the card is exactly as tall as what is in it - so
    // there is no empty band between the picture and the button on any size.
    // This is the staff app's own layout: the same screen there has never had
    // the gap, and the student app had it because the picture sat at the top of
    // a box that grew to fill the dialog.
    final screen = MediaQuery.of(context).size;
    final innerWidth = screen.width - 32 - 28;
    const double chromeHeight = 150; // title, caption, dots, button, paddings
    final available = math.max(120.0, screen.height * 0.88 - chromeHeight);
    final imageHeight = math.min(available, innerWidth / (1080 / 1472));
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              _title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: c.text,
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          SizedBox(
            height: imageHeight,
            child: PageView.builder(
              controller: _pages,
              itemCount: _images.length,
              onPageChanged: (i) => setState(() => _at = i),
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 0),
                child: Column(
                  children: [
                    // The picture fills the box it is given and is never
                    // stretched or cropped.
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox.expand(
                          child: Image.asset(
                            _images[i],
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _captions[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List<Widget>.generate(_images.length, (i) {
                final on = i == _at;
                return Container(
                  width: on ? 18 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: on ? kBlue : c.separator,
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  if (last) {
                    Navigator.of(context).pop(true);
                    return;
                  }
                  _pages.nextPage(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                  );
                },
                child: Text(
                  last ? _ok : _next,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The one-time reinstall a phone needs when its app was installed from the
/// old split files: a single universal APK cannot replace that install, so the
/// app says so plainly instead of letting the installer's generic "app not
/// installed" be the answer. Nothing is deleted by the app itself.
Future<void> showSplitReinstall(
  BuildContext context, {
  required bool ar,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final c = AppColors(Theme.of(dialogContext).brightness == Brightness.dark);
      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'التحديث ده محتاج تنزيل من جديد' : 'This update needs a reinstall',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Text(
          ar
              ? 'النسخة اللي على الموبايل اتركبت من ملفات مقسّمة، والنسخة الجديدة '
                  'ملف واحد، فالمثبت بيرفضها. الحل مرة واحدة بس: شيل التطبيق من '
                  'إعدادات الموبايل، ونزّل النسخة الجديدة من صفحة التحميل. بعد كده '
                  'كل التحديثات هتشتغل عادي من جوه التطبيق.'
              : 'The copy on this phone was installed from split files, and the '
                  'new one is a single file, so the installer refuses it. Once: '
                  'uninstall the app from the phone settings, then install the '
                  'new version from the download page. After that, every update '
                  'works from inside the app.',
          style: TextStyle(fontSize: 12.5, color: c.text, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(ar ? 'تم' : 'OK',
                style: TextStyle(fontSize: 12.5, color: c.secondary)),
          ),
        ],
      );
    },
  );
}
