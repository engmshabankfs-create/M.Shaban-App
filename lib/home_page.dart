import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'avatar.dart';
import 'hover.dart';
import 'main.dart' show AppScope, AppState;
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
    required this.onAccount,
    this.showAccount = true,
  });

  final void Function(ToolInfo) onOpenTool;
  final VoidCallback onOpenNotifications;
  final void Function(QuickTool) onOpenQuick;
  final VoidCallback onAccount;

  /// False when the desktop sidebar already carries the account, so the top
  /// bar is the bell and the lockup alone.
  final bool showAccount;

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
      // Design 7 he picked: the card is split in half, so it needs less
      // width before the next one fits. Five across a Windows window.
      final columns = (box.maxWidth / 205).floor().clamp(2, 6);
      // On a phone in Arabic the card's name may take two lines; with larger
      // system text the card grows by exactly what those two lines need.
      final extent = _phoneArabic(s)
          ? math.max(68.0,
              MediaQuery.textScalerOf(context).scale(11.5) * 1.2 * 2 + 36)
          : 68.0;
      return GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: extent,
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
                  ar: state.ar,
                  unreadCount: state.unreadCount,
                  onBell: widget.onOpenNotifications,
                  onAccount: widget.onAccount,
                  showAccount: widget.showAccount,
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
///
/// Mock B, the header he picked: the bell on the left, the lockup centred, and
/// the account in the right corner. The space the account needs is reserved
/// and taken out of the lockup's own box, so the name can never land on the
/// logo; the name is capped and ellipsised, the address is shortened from the
/// start, and a narrow phone keeps the picture alone.
class _Header extends StatelessWidget {
  const _Header({
    required this.dark,
    required this.ar,
    required this.unreadCount,
    required this.onBell,
    required this.onAccount,
    required this.showAccount,
  });

  final bool dark;
  final bool ar;
  final int unreadCount;
  final VoidCallback onBell;
  final VoidCallback onAccount;
  final bool showAccount;

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    final c = AppColors(dark);
    // The navy lockup disappears on a dark page, so dark mode uses the
    // light-on-dark artwork from his own logo set and draws it straight on
    // the page - no white plate behind it.
    final lockup = Image.asset(
      dark ? 'assets/header_lockup_dark.png' : 'assets/header_lockup.png',
      fit: BoxFit.contain,
    );
    final name = user == null
        ? ''
        : (user.name.isNotEmpty ? user.name : user.email.split('@').first);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          LayoutBuilder(builder: (context, box) {
            final plan = _HeaderPlan.forWidth(box.maxWidth);
            // A phone bar has no room for a centred lockup between two equal
            // corners: the bell keeps its 44, the lockup (when it is kept at
            // all) sits beside the bell at a legible size, and the account
            // block gets everything that is left, so the name is never cut.
            if (box.maxWidth < _kPhoneBar) {
              // Phone row, as he picked it: the bell on the left, the lockup
              // centred on the bar itself, and the account on the right with
              // the name under the photo. The lockup is capped so it keeps at
              // least 8dp of clear space on both sides at any phone width.
              const double bellW = 44;
              const double accountW = 76;
              const double wantW = 168;
              final freeW = box.maxWidth - bellW - accountW - 2 * _kPhoneClearance;
              final logoW = freeW.clamp(0.0, wantW);
              final logoH = logoW * 50 / 120;
              return SizedBox(
                height: 68,
                child: Stack(
                  children: [
                    if (logoW > 0)
                      Center(
                        child: SizedBox(
                          width: logoW,
                          height: logoH,
                          child: _PhoneLockup(dark: dark, width: logoW),
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: bellW,
                        child: _Bell(count: unreadCount, onTap: onBell),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: !showAccount || user == null
                          ? const SizedBox(width: accountW)
                          : _StackedAccount(
                              c: c,
                              name: name,
                              photo: user.photo,
                              width: accountW,
                              onTap: onAccount,
                            ),
                    ),
                  ],
                ),
              );
            }
            // Both corners take the same room, so the lockup stays in the
            // middle of the bar and not in the middle of what is left.
            final side = showAccount ? plan.side : 44.0;
            final logoMax = box.maxWidth - 2 * side - _HeaderPlan.gap;
            // The bell sits at the reading-end corner, the side away from the
            // sidebar: the left in Arabic, the right in English. A row lays its
            // children out in reading order, which put the bell on the sidebar
            // side in Arabic; the two corners are placed here by direction
            // instead, so the bar is the same drawing mirrored and the lockup
            // stays centred on the bar itself.
            return SizedBox(
              height: 96,
              child: Stack(
                children: [
                  if (plan.showLockup && logoMax > 0)
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: logoMax,
                          maxHeight: 96,
                        ),
                        child: lockup,
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SizedBox(
                      width: 44,
                      child: _Bell(count: unreadCount, onTap: onBell),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: SizedBox(
                      width: side,
                      child: !showAccount || user == null
                          ? const SizedBox.shrink()
                          : _AccountChip(
                              c: c,
                              rtl: ar,
                              name: name,
                              email: user.email,
                              photo: user.photo,
                              nameWidth: plan.nameWidth,
                              showEmail: plan.showEmail,
                              compact: plan.compact,
                              tightEmail: plan.tightEmail,
                              onTap: onAccount,
                            ),
                    ),
                  ),
                ],
              ),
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

/// The phone lockup, animated the way the opening moves its own: the mark is
/// there from the first frame and only the wordmark comes out from beside it.
/// It plays once in 3 seconds, then rests for 12, then starts again, so the
/// header never feels busy. With reduced motion asked for by the system, the
/// whole lockup is simply there.
class _PhoneLockup extends StatefulWidget {
  const _PhoneLockup({required this.dark, required this.width});

  final bool dark;
  final double width;

  @override
  State<_PhoneLockup> createState() => _PhoneLockupState();
}

class _PhoneLockupState extends State<_PhoneLockup>
    with SingleTickerProviderStateMixin {
  /// 3s of movement and 12s of rest, as approved.
  static const Duration _cycle = Duration(seconds: 15);

  /// The wordmark's beat, taken from the opening's own name interval.
  static const double _from = 1.35;
  static const double _to = 2.10;

  late final AnimationController _c =
      AnimationController(vsync: this, duration: _cycle);

  @override
  void initState() {
    super.initState();
    _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Proportions measured from the opening's own lockup, scaled to the
    // header's footprint so the two read as the same drawing.
    const double nameH0 = 84;
    final nameW0 = nameH0 * (widget.dark ? 2.599 : 2.645);
    final circle0 = nameH0 * 1.078;
    // The mirrored cut puts the wordmark's last letter against the mark,
    // so the air between them is wider than the first cut carried.
    final gap0 = nameH0 * 0.26;
    final f = widget.width / (circle0 + gap0 + nameW0);
    final circle = circle0 * f;
    final gap = gap0 * f;
    final nameH = nameH0 * f;
    final nameW = nameW0 * f;

    // His mirror of Dec 20: the wordmark on the left and the mark on the
    // right, so the name wipes out towards the other side.
    Widget row(double reveal) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRect(
              clipper: _RevealClipper(reveal),
              child: SizedBox(
                width: nameW,
                height: nameH,
                child: Image.asset(
                  widget.dark
                      ? 'assets/intro_name_dark.png'
                      : 'assets/intro_name.png',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
            SizedBox(width: gap),
            ClipOval(
              child: Image.asset(
                widget.dark ? 'assets/logo_dark.png' : 'assets/logo.png',
                width: circle,
                height: circle,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ],
        );

    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (still) {
      return Center(child: row(1));
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value * _cycle.inMilliseconds / 1000;
        final p = ((t - _from) / (_to - _from)).clamp(0.0, 1.0);
        return Center(child: row(Curves.easeInOut.transform(p)));
      },
    );
  }
}

/// The wordmark is wiped out from its edge beside the mark, so it comes out of
/// the air next to the mark and grows away from it - the opening's own wipe,
/// not its reflection. The picture does not move, and no layout is asked for
/// while it plays.
class _RevealClipper extends CustomClipper<Rect> {
  const _RevealClipper(this.reveal);

  final double reveal;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * reveal.clamp(0.0, 1.0), size.height);

  @override
  bool shouldReclip(_RevealClipper oldClipper) => oldClipper.reveal != reveal;
}

/// The phone account block: the photo with the name under it. The address is
/// not here - his rule of Dec 19 keeps the phone header to the photo and the
/// name, and the address lives in the desktop sidebar block.
class _StackedAccount extends StatelessWidget {
  const _StackedAccount({
    required this.c,
    required this.name,
    required this.photo,
    required this.width,
    required this.onTap,
  });

  final AppColors c;
  final String name;
  final String? photo;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = photo != null && photo!.isNotEmpty;
    // The picture is the signed-in account's own, never a fixed one. An
    // account without a picture gets the first letter of its name, so the
    // corner still says who is signed in.
    final initial = name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase();
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: has ? c.card : c.accent.withValues(alpha: 0.14),
              backgroundImage: has ? avatarImage(photo) : null,
              child: has
                  ? null
                  : Text(
                      initial,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.accent,
                      ),
                    ),
            ),
            const SizedBox(height: 2),
            Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the account block is allowed to take at a given width. The block keeps
/// its approved shape while the lockup still has room; when it does not, the
/// address goes, then the name, before the logo is allowed to shrink.
/// Below this width the bar uses the phone row instead of the desktop one.
const double _kPhoneBar = 560;

/// The clear space the phone lockup keeps from the bell and from the account
/// block on either side of it.
const double _kPhoneClearance = 8;

class _HeaderPlan {
  const _HeaderPlan({
    required this.nameWidth,
    required this.showEmail,
    required this.compact,
    required this.showLockup,
    this.tightEmail = false,
  });

  /// The name is capped, never given the whole corner.
  final double nameWidth;
  final bool showEmail;

  /// A narrow header shows the picture alone.
  final bool compact;

  /// On a phone there is only room for the domain, not for the tail before it.
  final bool tightEmail;

  /// The clear space the lockup keeps from the block on either side.
  static const double gap = 16;

  /// Picture 26 + the block's own padding, with no words beside it.
  static const double _pictureOnly = 44;

  double get blockWidth => compact
      ? _pictureOnly
      : 2 + 26 + 6 + nameWidth + 6;

  /// The room one corner takes, the bell's when the block is narrower.
  double get side => blockWidth > 44 ? blockWidth : 44;

  /// Whether the bar has room for the lockup as well. A lockup squeezed under
  /// this is not legible, and a legible name matters more than a small logo.
  final bool showLockup;

  /// The narrowest the lockup may be drawn.
  static const double legibleLockup = 96;

  /// Picture corner: chip padding plus the picture plus its gaps.
  static const double _chipFrame = 2 + 26 + 6 + 6;

  static _HeaderPlan forWidth(double w) {
    // Below 320dp the corner is the picture alone.
    if (w < 320) return _picture;
    // The name takes what it needs first, up to a share of the bar, so it is
    // never cut to "Mohamed S...". The lockup then gets what is left.
    final name = (w * 0.40).clamp(96.0, 180.0);
    final side = _chipFrame + name;
    final leftover = w - 2 * side - gap;
    return _HeaderPlan(
      nameWidth: name,
      showEmail: false,
      compact: false,
      showLockup: leftover >= legibleLockup,
    );
  }

  static const _HeaderPlan _picture = _HeaderPlan(
    nameWidth: 0,
    showEmail: false,
    compact: true,
    showLockup: true,
  );
}

/// The account as mock B draws it: a small round picture, the name capped and
/// ellipsised, and the tail of the address. The full address stays on the
/// account screen, so the header never puts it on show.
class _AccountChip extends StatelessWidget {
  const _AccountChip({
    required this.c,
    required this.rtl,
    required this.name,
    required this.email,
    required this.photo,
    required this.nameWidth,
    required this.showEmail,
    required this.compact,
    required this.tightEmail,
    required this.onTap,
    this.nameSize = 10,
    this.emailSize = 8,
  });

  final AppColors c;
  final bool rtl;
  final String name;
  final String email;
  final String? photo;
  final double nameWidth;
  final bool showEmail;
  final bool compact;
  final bool tightEmail;
  final VoidCallback onTap;
  final double nameSize;
  final double emailSize;

  /// `eng.m.shaban.kfs@gmail.com` becomes `…kfs@gmail.com`: enough to tell
  /// which account it is, not enough to read the whole address.
  static String shortEmail(String email, {bool tight = false}) {
    final at = email.indexOf('@');
    if (at <= 0) return email;
    final domain = email.substring(at);
    if (tight) return '…$domain';
    final local = email.substring(0, at);
    final tail = local.length > 3 ? local.substring(local.length - 3) : local;
    return '…$tail$domain';
  }

  /// A Latin name is cut at its end and an Arabic one at its start: the
  /// ellipsis has to fall where the reader stops, or the name reads backwards.
  static TextDirection directionOf(String value) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(value)
          ? TextDirection.rtl
          : TextDirection.ltr;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: InkWell(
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
                backgroundImage: photo != null && photo!.isNotEmpty
                    ? avatarImage(photo)
                    : null,
                child: photo != null && photo!.isNotEmpty
                    ? null
                    : Icon(Icons.person, size: 15, color: c.secondary),
              ),
              if (!compact) ...[
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: nameWidth),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: directionOf(name),
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontSize: nameSize,
                          fontWeight: FontWeight.w700,
                          color: c.text,
                        ),
                      ),
                      if (showEmail)
                        Text(
                          shortEmail(email, tight: tightEmail),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.start,
                          style: TextStyle(fontSize: emailSize, color: c.secondary),
                        ),
                    ],
                  ),
                ),
              ],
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
                  key: const ValueKey('bell-badge'),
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
          return Hover(
            radius: 20,
            shadow: false,
            child: Material(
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

/// Phones in Arabic only: the card carries the Arabic name alone, on up to two
/// lines. Windows and the English screen keep their two single lines.
bool _phoneArabic(S s) =>
    s.ar &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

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
    final rtl = Directionality.of(context) == TextDirection.rtl;
    // Design 7: the card is split in half - the two lines on one side, the
    // picture filling the other - and it is short enough that five fit
    // across a Windows window. The star keeps its place and its tap: it is
    // the same badge over the card, so the gesture he already uses still
    // lands where it did.
    return HoverLift(
      onTap: onTap,
      builder: (hovered) => Container(
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: hovered ? 0.10 : 0.06),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: hovered ? 0.09 : 0.05),
              blurRadius: hovered ? 24 : 18,
              offset: Offset(0, hovered ? 9 : 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding:
                              const EdgeInsetsDirectional.fromSTEB(10, 25, 8, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                tool.name(s.ar),
                                maxLines: _phoneArabic(s) ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  color: dark ? c.text : kNavy,
                                ),
                              ),
                              if (!_phoneArabic(s)) ...[
                                const SizedBox(height: 2),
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
                            ],
                          ),
                        ),
                      ),
                      // Half the card is the picture, and its inner edge
                      // fades into the card so there is no cut line between
                      // the picture and the words.
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(tool.photo, fit: BoxFit.cover),
                            PositionedDirectional(
                              start: rtl ? 0 : null,
                              end: rtl ? null : 0,
                              top: 0,
                              bottom: 0,
                              width: 26,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: rtl
                                        ? Alignment.centerRight
                                        : Alignment.centerLeft,
                                    end: rtl
                                        ? Alignment.centerLeft
                                        : Alignment.centerRight,
                                    colors: [
                                      c.card,
                                      c.card.withValues(alpha: 0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // The star sits on the card's own corner on the words
                  // side, 4px in, so the words start under it.
                  PositionedDirectional(
                    start: 4,
                    top: 4,
                    child: GestureDetector(
                      onTap: onStar,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 19,
                        height: 19,
                        decoration: BoxDecoration(
                          color: c.card,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.separator),
                        ),
                        child: Icon(
                          favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                          size: 13,
                          color: favorite ? kAmber : const Color(0xFF9A9A9F),
                        ),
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
