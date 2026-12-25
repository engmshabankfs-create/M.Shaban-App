import 'package:flutter/material.dart';

import 'main.dart' show AppScope;
import 'notify.dart';
import 'theme.dart';

/// The step right after the welcome screen: the two things Android will not
/// grant by itself, asked once, in the app, in order.
///
/// Every row is independent and can be skipped, the whole screen is answered
/// once per device, and it never comes back on its own - the notifications
/// page keeps the same two rows as the way back.
///
/// One honest limit is written on the screen instead of hidden: some phones
/// (Xiaomi among them) kill background work with a switch that Android gives
/// no app any way to ask for. That row opens the screen where it lives and
/// says so plainly; it is not a dialog, because none exists.
class FirstRunPermissionsPage extends StatefulWidget {
  const FirstRunPermissionsPage({super.key});

  @override
  State<FirstRunPermissionsPage> createState() =>
      _FirstRunPermissionsPageState();
}

class _FirstRunPermissionsPageState extends State<FirstRunPermissionsPage> {
  bool? _notifications;
  bool? _battery;
  String _maker = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final allowed = await notificationsAllowed();
    final exempt = await batteryExempt();
    final maker = await deviceManufacturer();
    if (!mounted) return;
    setState(() {
      _notifications = allowed;
      _battery = exempt;
      _maker = maker;
    });
  }

  bool get _isXiaomi {
    final m = _maker.toLowerCase();
    return m.contains('xiaomi') || m.contains('redmi') || m.contains('poco');
  }

  Future<void> _askNotifications() async {
    if (_busy) return;
    setState(() => _busy = true);
    await askNotifications();
    await _read();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _askBattery() async {
    if (_busy) return;
    setState(() => _busy = true);
    // The system's own one-tap dialog for this app. Where it cannot open, the
    // list of exempt apps is the fallback, so the row is never a dead end.
    final ok = await requestBatteryExemption();
    if (!ok) await openBatterySettings();
    await _read();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _finish() async {
    final state = AppScope.of(context);
    await state.finishPermissions();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors(state.dark);
    final ar = state.ar;
    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
          children: [
            Icon(Icons.notifications_active_outlined, size: 42, color: kBlue),
            const SizedBox(height: 14),
            Text(
              ar ? 'خطوتان عشان الإشعارات توصل' : 'Two steps so notifications arrive',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: c.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              ar
                  ? 'كل خطوة لوحدها، وتقدر تسيبها وتعملها بعدين من صفحة الإشعارات.'
                  : 'Each step stands alone; you can skip it and do it later from the notifications page.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.6, color: c.secondary),
            ),
            const SizedBox(height: 20),
            _row(
              c: c,
              icon: Icons.notifications_outlined,
              title: ar ? 'السماح بالإشعارات' : 'Allow notifications',
              body: _notifications == true
                  ? (ar ? 'مسموح ✓' : 'Allowed ✓')
                  : (ar
                      ? 'من غيرها مش هتوصلك أي رسالة.'
                      : 'Without it, no message can reach you.'),
              done: _notifications == true,
              action: ar ? 'اسألني' : 'Ask me',
              onTap: _busy ? null : _askNotifications,
            ),
            const SizedBox(height: 12),
            _row(
              c: c,
              icon: Icons.battery_saver_outlined,
              title: ar ? 'تشغيل الفحص في الخلفية' : 'Let the check run in the background',
              body: _battery == true
                  ? (ar ? 'مسموح ✓' : 'Allowed ✓')
                  : (ar
                      ? 'أندرويد بيوقف التطبيقات في الخلفية، والفحص محتاج يشتغل.'
                      : 'Android pauses background apps; the check needs to run.'),
              done: _battery == true,
              action: ar ? 'اسألني' : 'Ask me',
              onTap: _busy ? null : _askBattery,
            ),
            if (_isXiaomi) ...[
              const SizedBox(height: 12),
              _row(
                c: c,
                icon: Icons.settings_power_outlined,
                title: ar ? 'Autostart على شاومي' : 'Autostart on Xiaomi',
                body: ar
                    ? 'دي شاشة إعدادات، مش سؤال: شاومي مش بتسمح لأي تطبيق يسأل عنها. افتحها وفعّل M.Shaban، وبعدها ارجع.'
                    : 'This one is a settings screen, not a question: Xiaomi lets no app ask for it. Open it, allow M.Shaban, then come back.',
                done: false,
                action: ar ? 'افتح' : 'Open',
                onTap: _busy ? null : () async => openAutostartSettings(),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _finish,
                child: Text(
                  ar ? 'تمام، افتح التطبيق' : 'Done, open the app',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            TextButton(
              onPressed: _finish,
              child: Text(
                ar ? 'مش دلوقتي' : 'Not now',
                style: TextStyle(fontSize: 12.5, color: c.secondary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row({
    required AppColors c,
    required IconData icon,
    required String title,
    required String body,
    required bool done,
    required String action,
    required Future<void> Function()? onTap,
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
          Icon(done ? Icons.check_circle : icon,
              size: 20, color: done ? kBlue : c.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: c.text)),
                const SizedBox(height: 4),
                Text(body,
                    style: TextStyle(
                        fontSize: 11.5, height: 1.6, color: c.secondary)),
              ],
            ),
          ),
          if (!done && onTap != null) ...[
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
}
