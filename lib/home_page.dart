import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';
import 'tools_data.dart';

/// The home screen, built exactly to the design he approved: his lockup
/// floating at the top with the notification bell, a hairline under the header,
/// the search field, the quick chips, then the six section cards.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.onOpenTool,
    required this.onOpenNotifications,
    required this.onOpenQuick,
  });

  final void Function(ToolInfo) onOpenTool;
  final VoidCallback onOpenNotifications;
  final void Function(QuickTool) onOpenQuick;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Sections whose own name, English name or any tool inside them matches.
  List<ToolInfo> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return kCards;
    return kCards.where((t) {
      final hay = <String>[
        t.ar,
        t.en,
        t.subEn,
        t.subAr,
        for (final s in t.sub) ...[s.ar, s.en],
      ];
      return hay.any((v) => v.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);
    final cards = _visible;

    return Container(
      color: c.page,
      child: ListView(
        padding: EdgeInsets.only(bottom: 96 + MediaQuery.of(context).padding.bottom),
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  dark: state.dark,
                  unread: state.unread,
                  onBell: widget.onOpenNotifications,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _SearchField(
                    controller: _search,
                    hint: s.searchHint,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(height: 10),
                _Chips(s: s, onOpen: widget.onOpenQuick),
                _SectionTitle(s: s),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: cards.isEmpty
                      ? _NoResults(s: s, c: c)
                      : GridView.builder(
                          padding: EdgeInsets.zero,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            mainAxisExtent: 128,
                          ),
                          itemCount: cards.length,
                          itemBuilder: (context, i) => _SectionCard(
                            tool: cards[i],
                            s: s,
                            dark: state.dark,
                            onTap: () => widget.onOpenTool(cards[i]),
                          ),
                        ),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The floating lockup with the bell, closed by a hairline.
class _Header extends StatelessWidget {
  const _Header({
    required this.dark,
    required this.unread,
    required this.onBell,
  });

  final bool dark;
  final bool unread;
  final VoidCallback onBell;

  @override
  Widget build(BuildContext context) {
    final lockup = Image.asset(
      'assets/header_lockup.png',
      height: 104,
      fit: BoxFit.contain,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          Stack(
            children: [
              SizedBox(
                height: 106,
                width: double.infinity,
                child: Center(
                  child: dark
                      // The artwork is navy on transparent, so it needs a light
                      // plate to stay readable in dark mode.
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: lockup,
                        )
                      : lockup,
                ),
              ),
              PositionedDirectional(
                end: 0,
                top: 8,
                child: _Bell(unread: unread, onTap: onBell),
              ),
            ],
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.only(top: 2, left: 6, right: 6),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  kNavy.withValues(alpha: 0),
                  kNavy.withValues(alpha: 0.11),
                  kNavy.withValues(alpha: 0.11),
                  kNavy.withValues(alpha: 0),
                ],
                stops: const [0, 0.18, 0.82, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell({required this.unread, required this.onTap});

  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final page = AppColors(AppScope.of(context).dark).page;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        children: [
          Positioned.fill(
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Icon(
                Icons.notifications_none_rounded,
                size: 25,
                color: kNavy,
              ),
            ),
          ),
          if (unread)
            PositionedDirectional(
              start: 4,
              top: 5,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: kRed,
                  shape: BoxShape.circle,
                  border: Border.all(color: page, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(AppScope.of(context).dark);
    return Container(
      margin: const EdgeInsets.only(top: 13),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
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
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: c.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              cursorColor: kBlue,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: c.text,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: c.secondary,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: Icon(Icons.close_rounded, size: 16, color: c.secondary),
            ),
        ],
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.s, required this.onOpen});

  final S s;
  final void Function(QuickTool) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(AppScope.of(context).dark);
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: kQuickTools.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final q = kQuickTools[i];
          return Material(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onOpen(q),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: Image.asset(q.icon, width: 16, height: 16),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      q.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: c.dark ? c.text : kNavy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.s});

  final S s;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(AppScope.of(context).dark);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 16, 7),
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 14,
            decoration: BoxDecoration(
              color: kBlue,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            s.sections,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: c.dark ? c.text : kNavy,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.tool,
    required this.s,
    required this.dark,
    required this.onTap,
  });

  final ToolInfo tool;
  final S s;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(dark);
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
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
        borderRadius: BorderRadius.circular(14),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 88,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Edge to edge, no bars and no filler.
                      Image.asset(tool.photo, fit: BoxFit.cover),
                      PositionedDirectional(
                        start: 7,
                        top: 7,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: SizedBox(
                              width: 8,
                              height: 12,
                              child: CustomPaint(
                                painter: _ChevronPainter(
                                  color: kBlue,
                                  left: s.ar,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 6, 9, 7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tool.name(s.ar),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: dark ? c.text : kNavy,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          s.ar ? tool.subEn : tool.subAr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                            color: c.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.s, required this.c});

  final S s;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 34, color: c.secondary),
          const SizedBox(height: 10),
          Text(
            s.noResults,
            style: TextStyle(fontSize: 12.5, color: c.secondary),
          ),
        ],
      ),
    );
  }
}

/// A hairline chevron, drawn rather than taken from the icon font so its
/// direction is exactly the one in the approved design.
class _ChevronPainter extends CustomPainter {
  const _ChevronPainter({required this.color, required this.left});

  final Color color;
  final bool left;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final w = size.width;
    final h = size.height;
    final path = Path();
    if (left) {
      path.moveTo(w * 0.78, h * 0.08);
      path.lineTo(w * 0.22, h * 0.5);
      path.lineTo(w * 0.78, h * 0.92);
    } else {
      path.moveTo(w * 0.22, h * 0.08);
      path.lineTo(w * 0.78, h * 0.5);
      path.lineTo(w * 0.22, h * 0.92);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ChevronPainter old) =>
      old.color != color || old.left != left;
}
