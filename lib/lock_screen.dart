import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'strings.dart';
import 'theme.dart';

/// Full-screen lock shown on launch and when the app comes back from the
/// background while the lock is on.
class LockScreen extends StatelessWidget {
  const LockScreen({
    super.key,
    required this.s,
    required this.biometricsAvailable,
    required this.onBiometric,
    required this.onPasscode,
  });

  final S s;
  final bool biometricsAvailable;
  final VoidCallback onBiometric;
  final VoidCallback onPasscode;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: kHeaderGradient),
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 108,
                height: 108,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Image.asset('assets/logo.png', fit: BoxFit.contain),
              ),
              const SizedBox(height: 22),
              Text(
                s.appLocked,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.appLockedHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFCFE2FF),
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
              const Spacer(),
              if (biometricsAvailable)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onBiometric,
                      icon: const Icon(Icons.fingerprint_rounded, size: 22),
                      label: Text(
                        s.unlockFingerprint,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: kNavy,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: onPasscode,
                child: Text(
                  s.usePasscode,
                  style: const TextStyle(
                    color: Color(0xFFCFE2FF),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 26),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a passcode. Returns null when cancelled.
Future<String?> askPasscode(
  BuildContext context,
  S s, {
  required String title,
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        obscureText: true,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          counterText: '',
          hintText: s.passcodeHint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            final value = controller.text.trim();
            if (value.length < 4) return;
            Navigator.of(dialogContext).pop(value);
          },
          child: Text(s.confirm),
        ),
      ],
    ),
  );
}

/// Sets a new passcode: the two fields in one dialog, stacked, each with an eye
/// that shows what was typed. The mismatch is said in the same window, so a
/// typo does not close the one he already filled in and make him start over.
/// Returns the code when both match, null when he cancels.
Future<String?> askNewPasscode(
  BuildContext context,
  S s, {
  required String title,
  required String confirmTitle,
}) {
  final first = TextEditingController();
  final second = TextEditingController();
  var showFirst = false;
  var showSecond = false;
  String? error;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setLocal) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _passcodeField(
              controller: first,
              s: s,
              hint: s.passcodeHint,
              visible: showFirst,
              autofocus: true,
              onEye: () => setLocal(() => showFirst = !showFirst),
            ),
            const SizedBox(height: 12),
            _passcodeField(
              controller: second,
              s: s,
              hint: confirmTitle,
              visible: showSecond,
              autofocus: false,
              onEye: () => setLocal(() => showSecond = !showSecond),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  error!,
                  style: const TextStyle(fontSize: 11.5, color: kRed),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () {
              final a = first.text.trim();
              final b = second.text.trim();
              if (a.length < 4 || b.length < 4) {
                setLocal(() => error = s.passcodeHint);
                return;
              }
              if (a != b) {
                setLocal(() => error = s.passcodeMismatch);
                return;
              }
              Navigator.of(dialogContext).pop(a);
            },
            child: Text(s.confirm),
          ),
        ],
      ),
    ),
  );
}

/// One passcode box with its eye. The eye is the only way to see what was
/// typed: the box stays hidden until he asks, and hiding it again is one tap.
Widget _passcodeField({
  required TextEditingController controller,
  required S s,
  required String hint,
  required bool visible,
  required bool autofocus,
  required VoidCallback onEye,
}) {
  return TextField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    obscureText: !visible,
    maxLength: 6,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
      counterText: '',
      hintText: hint,
      border: const OutlineInputBorder(),
      suffixIcon: IconButton(
        onPressed: onEye,
        tooltip: visible ? (s.ar ? 'إخفاء' : 'Hide') : (s.ar ? 'إظهار' : 'Show'),
        icon: Icon(
          visible ? Icons.visibility_off_rounded : Icons.visibility_rounded,
          size: 20,
        ),
      ),
    ),
  );
}
