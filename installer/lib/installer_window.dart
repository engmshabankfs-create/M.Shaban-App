import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'copy.dart';

/// What the installer is doing, as the window shows it. One window, one of
/// these at a time: the states are the same window, not three windows.
enum InstallPhase { installing, completed, failed }

// The palette the design was approved in. Named here, so a colour is changed
// in one line instead of hunted through the file.
const Color _ink = Color(0xFFF2F7FF);
const Color _muted = Color(0xFFA9C6E4);
const Color _faint = Color(0xFF7FA3C8);
const Color _accent = Color(0xFF5BC8F5);
const Color _ok = Color(0xFF3DDC97);
const Color _err = Color(0xFFFF9A7A);
const Color _hairline = Color(0x47FFFFFF); // white at 28%
const Color _edge = Color(0x8C93C5FD); // the window's own 1px edge
const Color _blueprintTop = Color(0xFF0D2E57);
const Color _blueprintMiddle = Color(0xFF0A2547);
const Color _blueprintBottom = Color(0xFF081E3B);
const Color _closeRed = Color(0xFFE81123);

// The window the design was drawn at, and the two bars inside it.
const double windowWidth = 900;
const double windowHeight = 560;
const double titleBarHeight = 64;
const double footerHeight = 54;
const double _logoSize = 52;

/// The installer window: the drafting-grid backdrop, the title bar with the
/// mark, the three states, and the footer.
///
/// It draws only. What it is told to draw comes from [phase] and [progress],
/// and the three things a person can press come back as callbacks, so the same
/// widget is what a screenshot test paints and what the Windows build shows.
class InstallerWindow extends StatefulWidget {
  const InstallerWindow({
    super.key,
    required this.ar,
    required this.phase,
    this.progress = 0.62,
    this.step,
    this.onClose,
    this.onMinimize,
    this.onRetry,
    this.onOpen,
    this.onDrag,
  });

  /// Arabic (right to left) or English (left to right). Every edge in here is
  /// a logical one, so the whole window mirrors by itself.
  final bool ar;
  final InstallPhase phase;

  /// 0-1. Read only while installing; the window shows the whole number.
  final double progress;

  /// The line under the bar. The design's own sentence when null.
  final String? step;

  final VoidCallback? onClose;
  final VoidCallback? onMinimize;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;

  /// Called when the title bar is pulled: the window has no frame of its own,
  /// so this is how it moves.
  final VoidCallback? onDrag;

  @override
  State<InstallerWindow> createState() => _InstallerWindowState();
}

class _InstallerWindowState extends State<InstallerWindow>
    with SingleTickerProviderStateMixin {
  /// One turn every ten seconds, clockwise, the way the design drew it.
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  );

  @override
  void initState() {
    super.initState();
    if (widget.phase == InstallPhase.installing) _spin.repeat();
  }

  @override
  void didUpdateWidget(covariant InstallerWindow old) {
    super.didUpdateWidget(old);
    // The turning is the state, not decoration: it runs while the install runs
    // and stops the moment the state changes to completed or failed.
    if (widget.phase == InstallPhase.installing) {
      if (!_spin.isAnimating) _spin.repeat();
    } else if (_spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = InstallerCopy(widget.ar);
    return Directionality(
      textDirection: widget.ar ? TextDirection.rtl : TextDirection.ltr,
      child: Container(
        width: windowWidth,
        height: windowHeight,
        decoration: BoxDecoration(
          border: Border.all(color: _edge),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_blueprintTop, _blueprintMiddle, _blueprintBottom],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
        child: ClipRect(
          child: Stack(
            children: [
              // The drafting grid, then the four corner marks of a drawing.
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _BlueprintGrid()),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _CornerMarks()),
                ),
              ),
              Column(
                children: [
                  _titleBar(c),
                  Expanded(child: _body(c)),
                  _footer(c),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- title bar

  Widget _titleBar(InstallerCopy c) {
    return SizedBox(
      height: titleBarHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => widget.onDrag?.call(),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 14, end: 22),
              child: Row(
                children: [
                  // The mark sits at the inline start in both languages: left
                  // in English, right in Arabic, with the window buttons on
                  // the other side of the bar.
                  Image.asset(
                    'assets/logo_flat_white.png',
                    width: _logoSize,
                    height: _logoSize,
                    filterQuality: FilterQuality.high,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.appName, style: _text(18, weight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(c.appSubtitle, style: _text(11.5, color: _muted)),
                    ],
                  ),
                  const Spacer(),
                  _windowButtons(c),
                ],
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SizedBox(
                height: 1,
                child: CustomPaint(painter: _DashedLine(top: false)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _windowButtons(InstallerCopy c) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowButton(
          glyph: _Glyph.minimize,
          tooltip: c.minimizeLabel,
          onTap: widget.onMinimize,
        ),
        _WindowButton(
          glyph: _Glyph.maximize,
          tooltip: c.maximizeLabel,
          // The installer is one size by design, so there is nothing to
          // enlarge: the button is there because every Windows window has
          // one, and it says so by staying dim.
          onTap: null,
        ),
        _WindowButton(
          glyph: _Glyph.close,
          tooltip: c.closeLabel,
          onTap: widget.onClose,
          close: true,
        ),
      ],
    );
  }

  // --------------------------------------------------------------------- body

  Widget _body(InstallerCopy c) {
    final bodyHeight = windowHeight - titleBarHeight - footerHeight;
    return Stack(
      children: [
        // The faint rings at the inline end, half off the window.
        PositionedDirectional(
          end: -120,
          top: (bodyHeight - 380) / 2,
          child: const IgnorePointer(
            child: SizedBox(
              width: 380,
              height: 380,
              child: CustomPaint(painter: _Rings()),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 110),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: switch (widget.phase) {
                InstallPhase.installing => _installing(c),
                InstallPhase.completed => _completed(c),
                InstallPhase.failed => _failed(c),
              },
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _installing(InstallerCopy c) {
    return [
      _eyebrow(c.eyebrowInstalling, _accent, c.ar),
      const SizedBox(height: 20),
      SizedBox(
        width: 72,
        height: 72,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DashedRing(
                  radius: 31.5,
                  dash: 3,
                  gap: 4.5,
                  color: _accent.withValues(alpha: 0.55),
                  width: 1.05,
                ),
              ),
            ),
            // A transform, never a relayout: the text around the gear cannot
            // move because of the turn.
            RotationTransition(
              turns: _spin,
              child: SvgPicture.asset(
                'assets/gear.svg',
                width: 43.5,
                height: 43.5,
                colorFilter: const ColorFilter.mode(_accent, BlendMode.srcIn),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      _title(c.titleInstalling, c.ar),
      const SizedBox(height: 12),
      _status(c.statusInstalling),
      const SizedBox(height: 14),
      _percent(),
      const SizedBox(height: 14),
      SizedBox(
        width: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10, child: CustomPaint(painter: _Ruler())),
            const SizedBox(height: 2),
            SizedBox(
              height: 10,
              child: CustomPaint(painter: _Track(fill: _shown, rtl: widget.ar)),
            ),
            const SizedBox(height: 12),
            Text(
              widget.step ?? c.stepCopying,
              style: _text(14.5, color: _faint),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _completed(InstallerCopy c) {
    return [
      _eyebrow(c.eyebrowCompleted, _accent, c.ar),
      const SizedBox(height: 20),
      const SizedBox(
        width: 92,
        height: 92,
        child: CustomPaint(painter: _CheckMark()),
      ),
      const SizedBox(height: 20),
      _title(c.titleCompleted, c.ar),
      const SizedBox(height: 12),
      _status(c.statusCompleted),
      const SizedBox(height: 28),
      _Button(
        label: c.openNow,
        primary: true,
        ar: c.ar,
        onTap: widget.onOpen,
      ),
      const SizedBox(height: 16),
      Text(c.openingAutomatically, style: _text(14, color: _faint)),
    ];
  }

  List<Widget> _failed(InstallerCopy c) {
    return [
      _eyebrow(c.eyebrowFailed, _err, c.ar),
      const SizedBox(height: 20),
      const SizedBox(
        width: 92,
        height: 92,
        child: CustomPaint(painter: _AlertMark()),
      ),
      const SizedBox(height: 20),
      _title(c.titleFailed, c.ar),
      const SizedBox(height: 12),
      _status(c.statusFailed),
      const SizedBox(height: 28),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The order is the design's in both languages: the row itself
          // mirrors, so the primary button stays at the reading end.
          _Button(label: c.close, ar: c.ar, onTap: widget.onClose),
          const SizedBox(width: 12),
          _Button(
            label: c.tryAgain,
            primary: true,
            failed: true,
            ar: c.ar,
            onTap: widget.onRetry,
          ),
        ],
      ),
    ];
  }

  double get _shown => widget.progress.isNaN
      ? 0
      : widget.progress.clamp(0.0, 1.0).toDouble();

  Widget _percent() {
    final whole = (_shown * 100).round();
    // A percentage is a number, not a word: "62%" stays "62%" in Arabic too,
    // instead of the sign jumping to the other side of the digits.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$whole',
            style: _text(
              76,
              weight: FontWeight.w800,
              height: 1,
              features: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '%',
            style: _text(36, weight: FontWeight.w800, color: _accent, height: 1),
          ),
        ],
      ),
    );
  }

  Widget _eyebrow(String text, Color color, bool ar) {
    return Text(
      ar ? text : text.toUpperCase(),
      style: _text(
        12,
        weight: FontWeight.w800,
        color: color,
        letterSpacing: ar ? 0.26 : 3.8,
      ),
    );
  }

  Widget _title(String text, bool ar) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: _text(ar ? 38 : 37, weight: FontWeight.w800, height: 1.15),
    );
  }

  Widget _status(String text) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: _text(18, color: _muted, height: 1.55),
      ),
    );
  }

  // ------------------------------------------------------------------- footer

  Widget _footer(InstallerCopy c) {
    return SizedBox(
      height: footerHeight,
      child: Stack(
        children: [
          const Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SizedBox(
              height: 1,
              child: CustomPaint(painter: _DashedLine(top: true)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Row(
              children: [
                Text(c.footer, style: _text(13, color: _muted)),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0x59FFFFFF)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    c.pill,
                    style: _text(
                      12,
                      weight: FontWeight.w800,
                      letterSpacing: c.ar ? 0 : 1.7,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The app's one typeface. Every size in this file goes through here, so the
/// window has one hand and not a mixture.
TextStyle _text(
  double size, {
  FontWeight weight = FontWeight.w600,
  Color color = _ink,
  double? height,
  double? letterSpacing,
  List<FontFeature>? features,
}) {
  return TextStyle(
    fontFamily: 'SFArabic',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    fontFeatures: features,
  );
}

// ------------------------------------------------------------------- buttons

enum _Glyph { minimize, maximize, close }

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.glyph,
    required this.tooltip,
    required this.onTap,
    this.close = false,
  });

  final _Glyph glyph;
  final String tooltip;
  final VoidCallback? onTap;
  final bool close;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final hovered = _hover && enabled;
    final background = hovered
        ? (widget.close ? _closeRed : const Color(0x2E7F8CA0))
        : Colors.transparent;
    final colour = hovered && widget.close
        ? Colors.white
        : _ink.withValues(alpha: enabled ? 0.85 : 0.35);
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 46,
            height: 32,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: CustomPaint(
                size: widget.glyph == _Glyph.close
                    ? const Size(12, 12)
                    : const Size(11, 11),
                painter: _GlyphPainter(widget.glyph, colour),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.colour);

  final _Glyph glyph;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = colour
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    switch (glyph) {
      case _Glyph.minimize:
        canvas.drawLine(
          Offset(0.5, size.height / 2),
          Offset(size.width - 0.5, size.height / 2),
          p,
        );
      case _Glyph.maximize:
        canvas.drawRect(
          Rect.fromLTWH(1, 1, size.width - 2, size.height - 2),
          p,
        );
      case _Glyph.close:
        canvas.drawLine(const Offset(1.5, 1.5),
            Offset(size.width - 1.5, size.height - 1.5), p);
        canvas.drawLine(Offset(size.width - 1.5, 1.5),
            Offset(1.5, size.height - 1.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GlyphPainter old) =>
      old.colour != colour || old.glyph != glyph;
}

class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.ar,
    this.primary = false,
    this.failed = false,
    this.onTap,
  });

  final String label;
  final bool ar;
  final bool primary;
  final bool failed;
  final VoidCallback? onTap;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _hover = false;

  /// The label, with room around the Latin name in Arabic.
  ///
  /// The app's typeface gives a space between two Arabic words about 4px at
  /// this size, and the same space between Arabic and Latin reads as none:
  /// «فتحM.Shabanالآن». So the name is laid out between two gaps instead of
  /// between two spaces.
  Widget _label(Color colour) {
    final style = _text(
      widget.ar ? 17 : 16,
      weight: FontWeight.w800,
      color: colour,
    );
    const brand = 'M.Shaban';
    if (!widget.ar || !widget.label.contains(brand)) {
      return Text(widget.label, style: style);
    }
    final parts = widget.label.split(brand);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(parts.first.trim(), style: style),
        const SizedBox(width: 7),
        Text(brand, style: style),
        if (parts.length > 1 && parts[1].trim().isNotEmpty) ...[
          const SizedBox(width: 7),
          Text(parts[1].trim(), style: style),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    if (widget.primary) {
      background = widget.failed ? _err : _accent;
      foreground = widget.failed
          ? const Color(0xFF3B1408)
          : const Color(0xFF08233F);
    } else {
      background = _hover
          ? const Color(0x14FFFFFF)
          : const Color(0x0AFFFFFF);
      foreground = _ink;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          height: 48,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(4),
              border: widget.primary
                  ? null
                  : Border.all(color: const Color(0x73FFFFFF)),
            ),
            child: Padding(
              // The same room on both sides, and the label centred inside it
              // both ways: a fixed-height box with a plain child parks the
              // text at the top, which is what made it look tilted.
              // widthFactor keeps the button as wide as its words instead of
              // letting it stretch across the window.
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Center(widthFactor: 1.0, child: _label(foreground)),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ painters

/// The drafting grid: a line every 28px, a stronger one every 112px, drawn
/// over the window's gradient.
class _BlueprintGrid extends CustomPainter {
  const _BlueprintGrid();

  @override
  void paint(Canvas canvas, Size size) {
    final major = Paint()
      ..color = const Color(0x217AB2FF)
      ..strokeWidth = 1;
    final minor = Paint()
      ..color = const Color(0x0F7AB2FF)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 28) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        (x / 112).round() * 112 == x ? major : minor,
      );
    }
    for (double y = 0; y <= size.height; y += 28) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        (y / 112).round() * 112 == y ? major : minor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The four corner marks of a drawing, 12px in from each corner.
class _CornerMarks extends CustomPainter {
  const _CornerMarks();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x99FFFFFF)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    // Close to the window's own edge: the mark at the title bar's start is
    // 52px and starts 14px in, so a frame corner further in would be drawn
    // across the logo instead of beside it.
    const inset = 6.0;
    const arm = 14.0;
    // Top start, top end, bottom start, bottom end.
    canvas.drawPath(
      Path()
        ..moveTo(inset, inset + arm)
        ..lineTo(inset, inset)
        ..lineTo(inset + arm, inset),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - arm, inset)
        ..lineTo(size.width - inset, inset)
        ..lineTo(size.width - inset, inset + arm),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(inset, size.height - inset - arm)
        ..lineTo(inset, size.height - inset)
        ..lineTo(inset + arm, size.height - inset),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - inset - arm, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset)
        ..lineTo(size.width - inset, size.height - inset - arm),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A dashed hairline: the rule under the title bar and over the footer.
class _DashedLine extends CustomPainter {
  const _DashedLine({required this.top});

  final bool top;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _hairline
      ..strokeWidth = 1;
    final y = top ? 0.5 : size.height - 0.5;
    const dash = 4.0;
    const gap = 3.0;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + dash, size.width), y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The three faint circles and their tick marks at the inline end.
class _Rings extends CustomPainter {
  const _Rings();

  @override
  void paint(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final p = Paint()
      ..color = const Color(0x1AFFFFFF)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(centre, 178, p);
    // The dashed one, drawn by hand: a dashed circle is not a paint property.
    const dashes = 132;
    for (int i = 0; i < dashes; i++) {
      final a0 = (i / dashes) * math.pi * 2;
      final a1 = a0 + (math.pi * 2 / dashes) * (3 / 12);
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: 132),
        a0,
        a1 - a0,
        false,
        p,
      );
    }
    canvas.drawCircle(centre, 84, p);
    for (final (dx, dy, len) in const [
      (0.0, -1.0, 1.0),
      (0.0, 1.0, 1.0),
      (-1.0, 0.0, 1.0),
      (1.0, 0.0, 1.0),
    ]) {
      final from = centre + Offset(dx * 186, dy * 186);
      final to = centre + Offset(dx * (186 - 32 * len), dy * (186 - 32 * len));
      canvas.drawLine(from, to, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// A dashed ring around the gear.
class _DashedRing extends CustomPainter {
  const _DashedRing({
    required this.radius,
    required this.dash,
    required this.gap,
    required this.color,
    required this.width,
  });

  final double radius;
  final double dash;
  final double gap;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    final centre = Offset(size.width / 2, size.height / 2);
    final circumference = 2 * math.pi * radius;
    final step = (dash + gap) / circumference * math.pi * 2;
    final sweep = dash / circumference * math.pi * 2;
    for (double a = 0; a < math.pi * 2; a += step) {
      canvas.drawArc(
        Rect.fromCircle(center: centre, radius: radius),
        a,
        sweep,
        false,
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRing old) =>
      old.radius != radius || old.color != color || old.width != width;
}

/// The completed state's mark: a ring, a second dashed ring, and a tick.
class _CheckMark extends CustomPainter {
  const _CheckMark();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 96;
    canvas.save();
    canvas.scale(scale);
    final ring = Paint()
      ..color = _ok
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(const Offset(48, 48), 40, ring);
    final dashed = Paint()
      ..color = _ok.withValues(alpha: 0.55)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    const dashes = 44;
    for (int i = 0; i < dashes; i++) {
      final a0 = i / dashes * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(48, 48), radius: 40),
        a0,
        (math.pi * 2 / dashes) * 0.42,
        false,
        dashed,
      );
    }
    final tick = Paint()
      ..color = _ok
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(32, 49.5)
        ..lineTo(43, 60)
        ..lineTo(65, 37),
      tick,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The failed state's mark: a ring, an exclamation line, and its dot.
class _AlertMark extends CustomPainter {
  const _AlertMark();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 96;
    canvas.save();
    canvas.scale(scale);
    final ring = Paint()
      ..color = _err
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(const Offset(48, 48), 40, ring);
    final line = Paint()
      ..color = _err
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(48, 30), const Offset(48, 53), line);
    canvas.drawCircle(const Offset(48, 64), 3.2, Paint()..color = _err);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The ruler under the progress bar: a tick every 26px, the top half only.
class _Ruler extends CustomPainter {
  const _Ruler();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x8CFFFFFF)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 26) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height * 0.55), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// The progress line: a hairline box, the accent fill from the start edge,
/// and a soft glow under the fill the way the design drew it.
class _Track extends CustomPainter {
  const _Track({required this.fill, required this.rtl});

  final double fill;

  /// In Arabic the bar fills from the right, the way the sentence above it is
  /// read: a bar that grows from the other end reads as running backwards.
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(2),
    );
    canvas.drawRRect(rrect, Paint()..color = const Color(0x14FFFFFF));
    final width = (size.width - 2) * fill.clamp(0.0, 1.0);
    if (width > 0) {
      final bar = Rect.fromLTWH(
        rtl ? size.width - 1 - width : 1,
        1,
        width,
        size.height - 2,
      );
      // The glow: the same bar, blurred, behind the bar itself.
      canvas.drawRect(
        bar,
        Paint()
          ..color = _accent.withValues(alpha: 0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.drawRect(bar, Paint()..color = _accent);
    }
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0x80FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _Track old) =>
      old.fill != fill || old.rtl != rtl;
}
