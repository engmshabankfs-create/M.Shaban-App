import 'dart:io';

import 'package:flutter/material.dart';

/// Pointer feedback for anything clickable on desktop.
///
/// He asked for it in his own words: moving the mouse over a row in Settings
/// does nothing, and he cannot see what he is about to click. This paints a
/// quiet highlight and a soft shadow under the pointer, and it does nothing at
/// all on a phone - hover is a mouse idea and must never appear on touch.
class Hover extends StatefulWidget {
  const Hover({
    super.key,
    required this.child,
    this.radius = 12,
    this.highlight,
    this.shadow = true,
  });

  final Widget child;
  final double radius;

  /// The colour under the pointer. Defaults to the theme's own highlight.
  final Color? highlight;

  /// The soft lift under the pointer. Off for rows that already sit in a card.
  final bool shadow;

  static bool get _desktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  State<Hover> createState() => _HoverState();
}

class _HoverState extends State<Hover> {
  bool _on = false;

  @override
  Widget build(BuildContext context) {
    if (!Hover._desktop) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    final base = widget.highlight ??
        (Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.045));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _on = true),
      onExit: (_) => setState(() => _on = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: _on ? base : Colors.transparent,
          borderRadius: BorderRadius.circular(widget.radius),
          boxShadow: _on && widget.shadow
              ? [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ]
              : const [],
        ),
        child: widget.child,
      ),
    );
  }
}

/// The lift the course cards use, for any card that should feel like them: it
/// comes up four pixels and grows a little under the pointer, on one 160ms
/// curve. [builder] receives the pointer's state so the card can deepen its
/// own shadow with it, and nothing here changes layout - a scale and a
/// translation are drawn, not laid out, so a grid never shifts.
class HoverLift extends StatefulWidget {
  const HoverLift({super.key, required this.builder, this.onTap});

  final Widget Function(bool hovered) builder;
  final VoidCallback? onTap;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _over ? 1.015 : 1,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _over ? -4 : 0, 0),
            child: widget.builder(_over),
          ),
        ),
      ),
    );
  }
}
