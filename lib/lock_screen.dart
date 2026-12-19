import 'package:flutter/material.dart';

import 'brand_icon.dart';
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
                child: Image.asset(
                  BrandIcon.pngFor(context),
                  fit: BoxFit.contain,
                ),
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
