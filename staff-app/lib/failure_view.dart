import 'package:flutter/material.dart';

import 'shell_words.dart';

/// The one screen the app shows when the page does not open.
///
/// Every failing step ends here - the loopback server, the WebView2
/// environment, the navigation, the http answer, the watchdog - carrying the
/// reason that step actually gave, the whole log behind it behind «نسخ
/// التفاصيل», and the one action that can help: try again.
///
/// The screen is Arabic only. The machine's own words (a WebView2 error, an
/// http status, the log) are English, and they belong inside the copy - not
/// on the face of his app.
class PageFailureView extends StatelessWidget {
  const PageFailureView({
    super.key,
    required this.reason,
    required this.onCopy,
    required this.onRetry,
    required this.dark,
  });

  final String reason;
  final VoidCallback onCopy;
  final VoidCallback onRetry;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    const w = ShellWords(true);
    final fg = dark ? Colors.white : const Color(0xFF101014);
    final soft = dark ? Colors.white70 : const Color(0xFF3C3C43);
    return ColoredBox(
      color: dark ? const Color(0xFF101014) : Colors.white,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, size: 32, color: soft),
                const SizedBox(height: 12),
                Text(
                  w.pageError,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600, color: fg),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  reason,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: soft),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.tonal(
                      onPressed: onCopy,
                      child: const Text('نسخ التفاصيل'),
                    ),
                    FilledButton.tonal(
                      onPressed: onRetry,
                      child: const Text('حاول تاني'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
