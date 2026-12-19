import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'strings.dart';
import 'theme.dart';

/// The notification screen behind the bell. Nothing is wired to it yet, so it
/// shows its empty state.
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
        title: Text(
          s.notifications,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.text,
          ),
        ),
      ),
      body: Center(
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
                style: TextStyle(
                  fontSize: 12,
                  height: 1.7,
                  color: c.secondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
