import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'theme.dart';

/// The ways to reach him about a problem with the tools.
///
/// Email and WhatsApp are the values his own site publishes on its Contact tab.
/// Telegram is the handle he gave himself: @ENG_M_Shaban.
class Support {
  Support._();

  static const String whatsapp = 'https://wa.me/201094517814';
  static const String email = 'mailto:eng.m.shaban.kfs@gmail.com';
  static const String telegram = 'https://t.me/ENG_M_Shaban';

  /// A small sheet: the four ways to reach him, each opening the app that
  /// handles it. No form, no message box, nothing to fill in.
  static Future<void> open(BuildContext context, {required bool ar}) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final entries = <_Entry>[
      _Entry(
        icon: Icons.chat_bubble_rounded,
        color: const Color(0xFF25D366),
        label: 'WhatsApp',
        value: '01094517814',
        url: whatsapp,
      ),
      _Entry(
        icon: Icons.mail_rounded,
        color: const Color(0xFF8A8A8E),
        label: ar ? 'البريد الإلكتروني' : 'Email',
        value: 'eng.m.shaban.kfs@gmail.com',
        url: email,
      ),
      _Entry(
        icon: Icons.send_rounded,
        color: const Color(0xFF229ED9),
        label: 'Telegram',
        value: '@ENG_M_Shaban',
        url: telegram,
      ),
    ];
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.separator,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              ar ? 'تواصل مع الدعم' : 'Contact support',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                ar
                    ? 'لو في مشكلة في أي أداة، كلّمنا من هنا.'
                    : 'If a tool gives you trouble, reach us here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: c.secondary),
              ),
            ),
            const SizedBox(height: 10),
            for (final e in entries)
              _SupportRow(entry: e, c: c, ar: ar),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text(
                ar ? 'إغلاق' : 'Close',
                style: TextStyle(fontSize: 12.5, color: c.secondary),
              ),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class _Entry {
  const _Entry({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.url,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String url;
}

class _SupportRow extends StatelessWidget {
  const _SupportRow({required this.entry, required this.c, required this.ar});

  final _Entry entry;
  final AppColors c;
  final bool ar;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final uri = Uri.parse(entry.url);
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {}
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 11, 18, 11),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: entry.color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(entry.icon, size: 17, color: entry.color),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: c.text,
                    ),
                  ),
                  Text(
                    entry.value,
                    style: TextStyle(fontSize: 10.5, color: c.secondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.open_in_new_rounded, size: 15, color: c.secondary),
          ],
        ),
      ),
    );
  }
}
