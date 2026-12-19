import 'package:flutter/material.dart';

import 'main.dart' show AppScope, AppState;
import 'notices.dart';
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
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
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
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: state.notices.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _tile(
                context,
                state,
                state.notices[i],
                s,
                c,
              ),
            ),
    );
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
          ],
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    AppState state,
    AppNotice notice,
    S s,
    AppColors c,
  ) {
    final (icon, colour) = switch (notice.kind) {
      NoticeKind.update => (Icons.system_update_alt_rounded, kGreen),
      NoticeKind.tool => (Icons.grid_view_rounded, kBlue),
      NoticeKind.section => (Icons.new_releases_rounded, kGreen),
      NoticeKind.general => (Icons.notifications_none_rounded, kAmber),
    };

    return Material(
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
                            notice.title,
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
                      notice.body,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.6,
                        color: c.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
