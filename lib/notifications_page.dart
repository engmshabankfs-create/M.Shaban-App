import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'dart_log.dart';
import 'main.dart' show AppScope, AppState;
import 'notices.dart';
import 'notify.dart';
import 'push.dart';
import 'tool_actions.dart';
import 'tools_data.dart';
import 'strings.dart';
import 'theme.dart';
import 'tool_webview.dart';
import 'update_check.dart';

/// The bell's list. Every notice is a row that takes him to the place it is
/// about: a tool opens the tool, an update opens the update sheet, and a plain
/// message just marks itself read.
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, this.focusId});

  /// The message a tap came for: marked read already, and scrolled into view.
  final String? focusId;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
        automaticallyImplyLeading: false,
        // The way back sits on the end the language reads towards - far left
        // in Arabic, far right in English - not left to the bar's automatic
        // leading, which follows the text direction and put it on the right
        // in Arabic. The empty leading keeps the title where it was.
        leading: const SizedBox.shrink(),
        actions: [PageBack(color: c.text)],
        title: Text(
          s.notifications,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.text,
          ),
        ),
      ),
      body: state.notices.isEmpty
          ? _empty(context, s, c)
          : Column(
              children: [
                _clearAllRow(context, state, s, c),
                Expanded(
                  child: _NoticeList(
                    notices: state.notices,
                    focusId: focusId,
                    footer: _phoneRows(context, s, c),
                    tileOf: (context, notice, focused) =>
                        _tile(context, state, notice, s, c, focused: focused),
                  ),
                ),
              ],
            ),
    );
  }

  /// The one control here that takes something away: the whole bell, in one
  /// tap. It sits on its own line above the list, in the app's own red, and
  /// asks once - there is no undo behind it.
  Widget _clearAllRow(
      BuildContext context, AppState state, S s, AppColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => _confirmClearAll(context, state, s, c),
          icon: const Icon(Icons.delete_sweep_outlined, size: 18, color: kRed),
          label: Text(
            s.deleteAll,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: kRed,
            ),
          ),
          style: TextButton.styleFrom(
            backgroundColor: kRed.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmClearAll(
      BuildContext context, AppState state, S s, AppColors c) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          s.deleteAll,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Text(
          s.deleteAllBody,
          style: TextStyle(fontSize: 12.5, height: 1.6, color: c.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              s.cancel,
              style: TextStyle(fontSize: 12.5, color: c.secondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              s.deleteAll,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: kRed,
              ),
            ),
          ),
        ],
      ),
    );
    if (yes != true) return;
    state.clearNotices();
  }

  Widget _empty(BuildContext context, S s, AppColors c) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: kBlue.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_none_rounded,
                size: 34,
                color: kBlue,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              s.noNotifications,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.noNotificationsBody,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.7, color: c.secondary),
            ),
            const SizedBox(height: 22),
            _phoneRows(context, s, c),
          ],
        ),
      ),
    );
  }

  /// The two things only the phone can decide, at the bottom of the list.
  ///
  /// The app cannot turn its own permission back on: once it was refused, the
  /// switch lives in the system settings, and until now there was nothing in
  /// the app that said so. The background check is the same kind of switch:
  /// a phone that manages battery aggressively stops it, and the screen where
  /// that is undone is one tap from here.
  Widget _phoneRows(BuildContext context, S s, AppColors c) {
    if (!Platform.isAndroid) return const SizedBox.shrink();
    return FutureBuilder<bool>(
      future: notificationsAllowed(),
      builder: (context, snap) {
        final allowed = snap.data;
        return Column(
          children: [
            _PushRow(s: s, c: c, row: _settingsRow),
            if (allowed == false)
              _settingsRow(
                c,
                icon: Icons.notifications_off_outlined,
                title: s.ar ? 'النوتيفيكيشن مقفولة' : 'Notifications are off',
                body: s.ar
                    ? 'التليفون رافض نوتيفيكيشن التطبيق. افتح الإعدادات وسامح بيها.'
                    : 'The phone is refusing this app\'s notifications. Open the settings and allow them.',
                action: s.ar ? 'الإعدادات' : 'Settings',
                onTap: openNotificationSettings,
              ),
            // The row reads the exemption instead of assuming it is missing.
            // It stays either way: the check answers Doze only, the phone's own
            // task killer is invisible to it, and an update can take the
            // exemption away again.
            FutureBuilder<bool?>(
              future: batteryExempt(),
              builder: (context, snap) {
                final exempt = snap.data == true;
                return _settingsRow(
                  c,
                  icon: exempt
                      ? Icons.check_circle_outline
                      : Icons.battery_saver_outlined,
                  title: exempt
                      ? (s.ar
                          ? 'الفحص في الخلفية مسموح'
                          : 'The background check is allowed')
                      : (s.ar
                          ? 'خلي الفحص يشتغل في الخلفية'
                          : 'Keep the check running'),
                  body: exempt
                      ? (s.ar
                          ? 'التطبيق مستثنى من تحسين البطارية. لو الموبايل لسه بيقفله، افتح الإعدادات.'
                          : 'This app is exempt from battery optimisation. If the phone still stops it, open the settings.')
                      : (s.ar
                          ? 'لو الموبايل بيقفل تطبيقات الخلفية، استثني التطبيق من تحسين البطارية.'
                          : 'If the phone stops background apps, exempt this one from battery optimisation.'),
                  action: exempt
                      ? (s.ar ? 'الإعدادات' : 'Settings')
                      : (s.ar ? 'افتح' : 'Open'),
                  onTap: () async {
                    if (exempt) return openBatterySettings();
                    final ok = await requestBatteryExemption();
                    if (!ok) await openBatterySettings();
                    return true;
                  },
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _settingsRow(
    AppColors c, {
    required IconData icon,
    required String title,
    required String body,
    String? action,
    Future<bool> Function()? onTap,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: c.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: c.text)),
                const SizedBox(height: 4),
                Text(body,
                    style: TextStyle(
                        fontSize: 11.5, height: 1.6, color: c.secondary)),
              ],
            ),
          ),
          if (action != null && onTap != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () async {
                await onTap();
              },
              child: Text(action, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }

  /// Whether this update notice is already history: the version it announced
  /// is the one installed, or older. He is on 1.3.26 and the list still said
  /// «تحديث جديد: M.Shaban 1.3.26» with «دلوقتي» under it.
  static bool _alreadyInstalled(AppNotice notice, bool ar) {
    if (notice.kind != NoticeKind.update) return false;
    final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(
        '${notice.title} ${notice.body}');
    if (m == null) return false;
    int part(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
    final theirs = [part(1), part(2), part(3)];
    final mine = kAppVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    while (mine.length < 3) {
      mine.add(0);
    }
    for (var i = 0; i < 3; i++) {
      if (mine[i] > theirs[i]) return true;
      if (mine[i] < theirs[i]) return false;
    }
    return true; // the same version: it is already here
  }

  /// How old a notice is, in the words a person uses: now, minutes, the time
  /// today or yesterday, then the date.
  static String _stamp(int ms, bool ar) {
    final at = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final gap = now.difference(at);
    String two(int n) => n.toString().padLeft(2, '0');
    final hm = '${two(at.hour)}:${two(at.minute)}';
    if (gap.inMinutes < 1) return ar ? 'دلوقتي' : 'now';
    if (gap.inMinutes < 60) {
      return ar ? 'من ${gap.inMinutes} دقيقة' : '${gap.inMinutes} min ago';
    }
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    if (sameDay) return ar ? 'النهاردة $hm' : 'today $hm';
    final y = now.subtract(const Duration(days: 1));
    if (at.year == y.year && at.month == y.month && at.day == y.day) {
      return ar ? 'امبارح $hm' : 'yesterday $hm';
    }
    final date = '${at.day}/${at.month}/${at.year}';
    return ar ? '$date $hm' : '$date $hm';
  }

  Widget _tile(
    BuildContext context,
    AppState state,
    AppNotice notice,
    S s,
    AppColors c, {
    bool focused = false,
  }) {
    // An update notice reads the same whatever build wrote it: the words he
    // chose, with no version number in them. The old ones are already stored
    // with a number in their text, so the words are chosen here, at the
    // moment the list draws them, and the stored text is only used to tell
    // whether that update is history by now.
    final (title, body) = notice.kind == NoticeKind.update
        ? (s.ar ? 'التطبيق اتحدّث' : 'The app has been updated',
           s.ar
               ? 'نزّل النسخة الجديدة عشان الأدوات الجديدة توصلك.'
               : 'Download the new version to get the new tools.')
        : (notice.title, notice.body);
    final (icon, colour) = switch (notice.kind) {
      NoticeKind.update => (Icons.system_update_alt_rounded, kGreen),
      NoticeKind.tool => (Icons.grid_view_rounded, kBlue),
      NoticeKind.section => (Icons.new_releases_rounded, kGreen),
      NoticeKind.general => (Icons.notifications_none_rounded, kAmber),
    };

    final card = Material(
      color: c.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(context, state, notice),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colour.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 18, color: colour),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                        ),
                        if (!notice.read)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: kRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.6,
                        color: c.secondary,
                      ),
                    ),
                    if (notice.createdAt > 0) ...[
                      const SizedBox(height: 5),
                      Text(
                        _alreadyInstalled(notice, s.ar)
                            ? (s.ar ? 'مكتمل' : 'done')
                            : _stamp(notice.createdAt, s.ar),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: c.secondary.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!focused) return card;
    // The one he tapped wears a ring, so it is obvious which message the
    // notification was about when the list is long.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kBlue, width: 1.5),
      ),
      child: card,
    );
  }

  Future<void> _open(
      BuildContext context, AppState state, AppNotice notice) async {
    state.markNoticeRead(notice);
    switch (notice.kind) {
      case NoticeKind.tool:
        final id = notice.toolId;
        if (id == null) return;
        if (!context.mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ToolWebViewPage(title: notice.title, toolId: id),
          ),
        );
      case NoticeKind.section:
        final id = notice.toolId;
        if (id == null) return;
        for (final card in kCards) {
          if (card.id == id) {
            if (!context.mounted) return;
            await openTool(context, card);
            return;
          }
        }
      case NoticeKind.update:
        if (!context.mounted) return;
        await maybeShowAppUpdate(context, ar: state.ar);
      case NoticeKind.general:
        break;
    }
  }
}

/// The state of this device's own push token, in one line.
///
/// A student whose token was never stored gets nothing, ever, and used to have
/// no way of knowing: the write's result was logged on Windows and the phone
/// showed nothing. Signed out and not registered are two different rows,
/// because a student who simply signed out must not read it as broken push.
class _PushRow extends StatefulWidget {
  const _PushRow({required this.s, required this.c, required this.row});

  final S s;
  final AppColors c;
  final Widget Function(
    AppColors c, {
    required IconData icon,
    required String title,
    required String body,
    String? action,
    Future<bool> Function()? onTap,
  }) row;

  @override
  State<_PushRow> createState() => _PushRowState();
}

class _PushRowState extends State<_PushRow> {
  PushRecord? _rec;
  bool _busy = false;

  /// Why the last attempt did not finish. The row used to sit on «بيتسجل...»
  /// for ever: the registration call had no timeout and no error path, so a
  /// request that never answered left the screen saying "registering" with
  /// nothing to press.
  String _fail = '';

  /// How long one registration attempt may take before it is called failed.
  static const Duration _limit = Duration(seconds: 20);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rec = await readPushState();
    if (mounted) setState(() => _rec = rec);
  }

  Future<bool> _retry() async {
    if (_busy) return false;
    final app = AppScope.of(context);
    final ar = widget.s.ar;
    setState(() {
      _busy = true;
      _fail = '';
    });
    try {
      // The phone's own switch first: retrying a registration the system will
      // refuse anyway is the loop he was stuck in.
      if (!await notificationsAllowed()) {
        if (mounted) {
          setState(() => _fail = ar
              ? 'التليفون رافض إشعارات التطبيق. سامحها من إعدادات الجهاز الأول.'
              : 'The phone is refusing this app\'s notifications. Allow them in the phone settings first.');
        }
        return false;
      }
      await startPush(
        uid: app.auth.user?.id,
        email: app.auth.user?.email,
        idToken: app.auth.token,
      ).timeout(_limit);
    } on TimeoutException {
      DartLog.line('dart: push registration timed out after ${_limit.inSeconds}s');
      if (mounted) {
        setState(() => _fail = ar
            ? 'التسجيل ما خلصش في ${_limit.inSeconds} ثانية. اتأكد من النت وجرب تاني.'
            : 'Registration did not finish in ${_limit.inSeconds} seconds. Check the connection and try again.');
      }
    } catch (e) {
      DartLog.line('dart: push registration failed: $e');
      if (mounted) {
        setState(() => _fail = ar ? 'التسجيل فشل: $e' : 'Registration failed: $e');
      }
    } finally {
      if (mounted) {
        await _load();
        if (mounted) setState(() => _busy = false);
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final c = widget.c;
    final signedOut = (AppScope.of(context).auth.user?.id ?? '').isEmpty;
    if (signedOut) {
      return widget.row(c,
          icon: Icons.person_off_outlined,
          title: s.pushSignedOut,
          body: s.pushSignedOutBody);
    }
    final rec = _rec;
    if (rec == null) return const SizedBox.shrink();
    if (rec.state == PushWrite.ok) {
      return widget.row(c,
          icon: Icons.notifications_active_outlined,
          title: s.pushOk,
          body: s.pushOkBody);
    }
    // The reason, when the app has one, under the plain sentence: without it
    // the row says only that nothing works, which is the symptom the student
    // already knows.
    var body = rec.detail.isEmpty ? s.pushOffBody : '${s.pushOffBody}\n${rec.detail}';
    if (_fail.isNotEmpty) body = '$_fail\n$body';
    return widget.row(
      c,
      icon: Icons.notifications_off_outlined,
      title: s.pushOff,
      body: body,
      action: _busy ? s.pushBusy : s.pushRetry,
      onTap: _retry,
    );
  }
}

/// The rows, plus the one the tap came for. A plain ListView cannot be told to
/// scroll to an item, so the focused row carries a key and is scrolled to once
/// the first frame is laid out.
class _NoticeList extends StatefulWidget {
  const _NoticeList({
    required this.notices,
    required this.focusId,
    required this.footer,
    required this.tileOf,
  });

  final List<AppNotice> notices;
  final String? focusId;
  final Widget footer;
  final Widget Function(BuildContext, AppNotice, bool) tileOf;

  @override
  State<_NoticeList> createState() => _NoticeListState();
}

class _NoticeListState extends State<_NoticeList> {
  final GlobalKey _focusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.focusId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _focusKey.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 250),
        alignment: 0.1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: widget.notices.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == widget.notices.length) return widget.footer;
        final notice = widget.notices[i];
        final focused = widget.focusId != null && notice.id == widget.focusId;
        final tile = widget.tileOf(context, notice, focused);
        return focused ? KeyedSubtree(key: _focusKey, child: tile) : tile;
      },
    );
  }
}
