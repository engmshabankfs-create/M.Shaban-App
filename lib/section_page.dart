import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

/// A section screen: the section's title at the top with a back control, then
/// its tools as centred cards, each with its own logo, its Arabic name and the
/// English name under it. When the section's tools are not built yet it says
/// "قريباً" inside instead of opening anything.
class SectionPage extends StatelessWidget {
  const SectionPage({super.key, required this.tool, this.onOpenSub});

  final ToolInfo tool;

  /// What a card does when it is tapped. The caller owns the navigation.
  final void Function(SubTool)? onOpenSub;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(tool: tool, s: s, c: c, rtl: rtl),
            Expanded(
              child: tool.sub.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [_ComingSoon(s: s, c: c, tool: tool)],
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final width = (constraints.maxWidth - 72 - 14) / 2;
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(36, 16, 36, 24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight - 40,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  s.chooseTool,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: c.secondary,
                                  ),
                                ),
                                const SizedBox(height: 30),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 14,
                                  runSpacing: 14,
                                  children: [
                                    for (final sub in tool.sub)
                                      _ToolCard(
                                        sub: sub,
                                        tool: tool,
                                        s: s,
                                        c: c,
                                        dark: state.dark,
                                        width: width,
                                        favorite: sub.id != null &&
                                            state.isFavorite(sub.id!),
                                        onStar: sub.id == null
                                            ? null
                                            : () => state.toggleFavorite(sub.id!),
                                        onTap: () => onOpenSub?.call(sub),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Title and its subtitle on one side, the back control on the other.
class _Header extends StatelessWidget {
  const _Header({
    required this.tool,
    required this.s,
    required this.c,
    required this.rtl,
  });

  final ToolInfo tool;
  final S s;
  final AppColors c;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 16, 2),
      // The way back sits at the far left of every screen, in both languages:
      // the row reads left to right so the button is the first thing on the
      // left, and the title keeps the direction it is written in.
      // The way back sits at the far end of the bar's reading direction: the
      // far left in Arabic, the far right in English.
      child: Row(
        textDirection: rtl ? TextDirection.ltr : TextDirection.rtl,
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              size: 30,
              color: c.text,
            ),
            tooltip: s.back,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tool.name(s.ar),
                  textAlign: rtl ? TextAlign.right : TextAlign.left,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  tool.subtitle(s.ar),
                  textAlign: rtl ? TextAlign.right : TextAlign.left,
                  style: TextStyle(fontSize: 11.5, color: c.secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One tool inside a section: logo, Arabic name, English name under it.
class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.sub,
    required this.tool,
    required this.s,
    required this.c,
    required this.dark,
    required this.width,
    required this.onTap,
    required this.favorite,
    this.onStar,
  });

  final SubTool sub;
  final ToolInfo tool;
  final S s;
  final AppColors c;
  final bool dark;
  final double width;
  final VoidCallback onTap;
  final bool favorite;
  final VoidCallback? onStar;

  @override
  Widget build(BuildContext context) {
    final logo = sub.icon.isEmpty
        ? Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: kNavy,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(tool.icon, color: Colors.white, size: 34),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.asset(sub.icon, width: 78, height: 78),
          );

    return SizedBox(
      width: width,
      // Tall enough for two lines of the name and two of the other language:
      // at 171 the second line was cut off on the English names, which are
      // longer than the Arabic ones. The boxes below add up to 190, so the
      // card leaves two pixels of slack rather than an overflow band.
      height: 192,
      child: Container(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
                    child: Column(
                      children: [
                        logo,
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 40,
                          child: Center(
                            // Shrunk to fit rather than cut: a long name is
                            // drawn whole, a little smaller, and the ellipsis
                            // never eats the end of it.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: width - 24,
                                child: Text(
                                  sub.name(s.ar),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                    color: dark ? c.text : kNavy,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        SizedBox(
                          height: 30,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: width - 24,
                                child: Text(
                                  s.ar ? sub.en : sub.ar,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                    color: c.secondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onStar != null)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton(
                        onPressed: onStar,
                        iconSize: 20,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          favorite ? Icons.star_rounded : Icons.star_border_rounded,
                          color: favorite ? kAmber : c.secondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.s, required this.c, required this.tool});

  final S s;
  final AppColors c;
  final ToolInfo tool;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: tool.color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(tool.icon, size: 28, color: tool.color),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: kAmber.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              s.soon,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF8A5A00),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            s.sectionSoonBody,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.7,
              color: c.secondary,
            ),
          ),
        ],
      ),
    );
  }
}
