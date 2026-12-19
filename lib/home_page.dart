import 'package:flutter/material.dart';

import 'main.dart' show AppScope, AppState;
import 'account_page.dart';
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

  Widget _grid(List<ToolInfo> cards, AppState state, S s) {
    return LayoutBuilder(builder: (context, box) {
      // On a desktop window the same cards fill the row instead of being
      // stretched across it: two on a phone, up to four when there is room.
      final columns = (box.maxWidth / 300).floor().clamp(2, 4);
      return GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 128,
        ),
        itemCount: cards.length,
        itemBuilder: (context, i) => ToolCard(
          tool: cards[i],
          s: s,
          dark: state.dark,
          favorite: state.isFavorite(cards[i].id),
          onStar: () => state.toggleFavorite(cards[i].id),
          onTap: () => widget.onOpenTool(cards[i]),
        ),
      );
    });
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
                  unreadCount: state.unreadCount,
                  onBell: widget.onOpenNotifications,
                  // The account sits small in the header's empty corner; the
                  // full name, email and mobile live on the account screen.
                  accountName: state.auth.user == null
                      ? null
                      : (state.auth.user!.name.isNotEmpty
                          ? state.auth.user!.name
                          : state.auth.user!.email),
                  accountEmail: state.auth.user?.email,
                  accountPhoto: state.auth.user?.photo,
                  onAccount: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AccountPage()),
                  ),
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
                // Starred tools live in the Favourites screen, not here.
                _SectionTitle(s: s),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: cards.isEmpty
                      ? _NoResults(s: s, c: c)
                      : _grid(cards, state, s),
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
    required this.unreadCount,
    required this.onBell,
    required this.accountName,
    required this.accountEmail,
    required this.accountPhoto,
    required this.onAccount,
  });

  final bool dark;
  final int unreadCount;
  final VoidCallback onBell;
  final String? accountName;
  final String? accountEmail;
  final String? accountPhoto;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) {
    // The navy lockup disappears on a dark page, so dark mode uses the
    // light-on-dark artwork from his own logo set and draws it straight on
    // the page - no white plate behind it.
    final lockup = Image.asset(
      dark ? 'assets/header_lockup_dark.png' : 'assets/header_lockup.png',
      height: 96,
      fit: BoxFit.contain,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          // The lockup keeps its own space and the account keeps the corner:
          // the space given to the account is taken out of the lockup's box,
          // so the two can never sit on top of each other. On a narrow phone
          // the account drops its text and stays a picture.
          LayoutBuilder(builder: (context, box) {
            final narrow = box.maxWidth < 320;
            final startSpace =
                accountEmail == null ? 0.0 : (narrow ? 44.0 : 118.0);
            return Stack(
              children: [
                SizedBox(
                  height: 96,
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: 56 + startSpace,
                      end: 56,
                    ),
                    child: Center(child: lockup),
                  ),
                ),
                if (accountEmail != null)
                  PositionedDirectional(
                    start: 0,
                    top: 22,
                    child: _AccountChip(
                      c: AppColors(dark),
                      name: accountName ?? '',
                      email: accountEmail!,
                      photo: accountPhoto,
                      onTap: onAccount,
                      compact: narrow,
                    ),
                  ),
                PositionedDirectional(
                  end: 0,
                  top: 8,
                  child: _Bell(count: unreadCount, onTap: onBell),
                ),
              ],
            );
          }),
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

/// The account as it appears in the header: a small round picture, the name,
/// and the tail of the email only. The full address stays on the account
/// screen, so the header never puts it on show.
class _AccountChip extends StatelessWidget {
  const _AccountChip({
    required this.c,
    required this.name,
    required this.email,
    required this.photo,
    required this.onTap,
    this.compact = false,
  });

  final AppColors c;
  final String name;
  final String email;
  final String? photo;
  final VoidCallback onTap;

  /// A narrow header shows the picture alone: no room for text without
  /// pushing it into the lockup.
  final bool compact;

  /// `eng.m.shaban.kfs@gmail.com` becomes `…kfs@gmail.com`: enough to tell
  /// which account it is, not enough to read the whole address.
  static String shortEmail(String email) {
    final at = email.indexOf('@');
    if (at <= 0) return email;
    final local = email.substring(0, at);
    final tail = local.length > 3 ? local.substring(local.length - 3) : local;
    return '…$tail${email.substring(at)}';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: c.card,
              backgroundImage:
                  photo != null && photo!.isNotEmpty ? NetworkImage(photo!) : null,
              child: photo != null && photo!.isNotEmpty
                  ? null
                  : Icon(Icons.person, size: 15, color: c.secondary),
            ),
            if (!compact) ...[
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 84),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                  Text(
                    shortEmail(email),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 8, color: c.secondary),
                  ),
                ],
              ),
            ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The signed-in account: its picture, the name he registered with, and the
/// email under it. Tapping anywhere on it opens the account screen.
class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.c,
    required this.name,
    required this.email,
    required this.photo,
    required this.onTap,
  });

  final AppColors c;
  final String name;
  final String email;
  final String? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
          child: Row(
            children: [
              AccountAvatar(
                photo: photo,
                name: name,
                size: 34,
                background: c.page,
                border: c.separator,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: c.secondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: c.secondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = AppScope.of(context).dark;
    final page = AppColors(dark).page;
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
                color: dark ? const Color(0xFFE6E9EE) : kNavy,
              ),
            ),
          ),
          // A number, never a bare dot: one notice shows 1, two show 2, and
          // nothing at all shows nothing.
          if (count > 0)
            PositionedDirectional(
              start: 1,
              top: 2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: kRed,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: page, width: 1.5),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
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
  const _SectionTitle({required this.s, this.label});

  final S s;
  final String? label;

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
            label ?? s.sections,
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

class ToolCard extends StatelessWidget {
  const ToolCard({
    required this.tool,
    required this.s,
    required this.dark,
    required this.onTap,
    required this.favorite,
    required this.onStar,
  });

  final ToolInfo tool;
  final S s;
  final bool dark;
  final VoidCallback onTap;
  final bool favorite;
  final VoidCallback onStar;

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
                      // One tap stars the tool, another takes it back.
                      PositionedDirectional(
                        end: 6,
                        top: 6,
                        child: GestureDetector(
                          onTap: onStar,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.94),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              favorite
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 17,
                              color: favorite ? kAmber : const Color(0xFF9A9A9F),
                            ),
                          ),
                        ),
                      ),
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
