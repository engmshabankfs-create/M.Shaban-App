import 'package:flutter/material.dart';

import 'main.dart' show AppScope, AppState;
import 'theme.dart';

/// The first thing a new install shows: one question per screen. The language
/// first, then the look, then a short summary and the way in. The answers are
/// saved on the device, so it never asks again. The same screen opens from
/// settings, where the last button reads "Done" and closes it.
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, this.editing = false});

  /// True when it was opened from settings: there is a bar to go back to and
  /// the last button closes the screen instead of opening the app.
  final bool editing;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  /// 0 asks the language, 1 the look, 2 is the last word before the app opens.
  /// From settings there is no third step: the choices are the whole errand.
  int _step = 0;

  int get _lastStep => widget.editing ? 1 : 2;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors(state.dark);
    final ar = state.ar;
    final last = _step >= _lastStep;

    return Scaffold(
      backgroundColor: c.page,
      appBar: widget.editing
          ? AppBar(
              backgroundColor: c.page,
              elevation: 0,
              foregroundColor: c.text,
              automaticallyImplyLeading: false,
              // The way back on the end the language reads towards, and the
              // empty leading keeps the title where it was.
              leading: const SizedBox.shrink(),
              actions: [PageBack(color: c.text)],
              title: Text(
                ar ? 'اللغة والمظهر' : 'Language and appearance',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.text,
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          // The lockup gets the top of the screen on a soft wash of the accent
          // that fades into the page, so the opening has a shape of its own.
          _heroBand(state, c),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _dots(c, _step),
                      const SizedBox(height: 22),
                      if (_step == 0) ...[
                        _title(c, ar ? 'اختار اللغة' : 'Choose your language'),
                        const SizedBox(height: 6),
                        _subtitle(
                          c,
                          ar
                              ? 'سيتحدث التطبيق باللغة التي تختارها'
                              : 'The app will speak the language you pick',
                        ),
                        const SizedBox(height: 22),
                        _bigOption(c, 'العربية', state.ar,
                            () => state.setLang(true)),
                        const SizedBox(height: 10),
                        _bigOption(c, 'English', !state.ar,
                            () => state.setLang(false)),
                      ] else if (_step == 1) ...[
                        _title(c, ar ? 'اختار المظهر' : 'Choose the look'),
                        const SizedBox(height: 6),
                        _subtitle(
                          c,
                          ar
                              ? 'تقدر تغيّرها في أي وقت من الإعدادات'
                              : 'You can change it any time in settings',
                        ),
                        const SizedBox(height: 22),
                        _bigOption(c, ar ? 'فاتح' : 'Light',
                            state.themeMode == 'light',
                            () => state.setThemeMode('light')),
                        const SizedBox(height: 10),
                        _bigOption(c, ar ? 'غامق' : 'Dark',
                            state.themeMode == 'dark',
                            () => state.setThemeMode('dark')),
                        const SizedBox(height: 10),
                        _bigOption(c, ar ? 'زي الجهاز' : 'System',
                            state.themeMode == 'system',
                            () => state.setThemeMode('system')),
                      ] else ...[
                        _title(c, ar ? 'كل شيء جاهز' : 'All set'),
                        const SizedBox(height: 6),
                        _subtitle(
                          c,
                          ar
                              ? 'دوس ابدأ وادخل على أدواتك'
                              : 'Tap start and your tools are ready',
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: c.card,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: c.separator),
                          ),
                          child: Column(
                            children: [
                              _summary(
                                c,
                                ar ? 'اللغة' : 'Language',
                                state.ar ? 'العربية' : 'English',
                              ),
                              const SizedBox(height: 10),
                              _summary(
                                c,
                                ar ? 'المظهر' : 'Appearance',
                                _themeLabel(state.themeMode, ar),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            // A navy action, so the chosen option above it
                            // stays the only accent-blue block on the screen.
                            backgroundColor: state.dark ? kNavy2 : kNavy,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () {
                            if (!last) {
                              setState(() => _step += 1);
                              return;
                            }
                            _finish(state);
                          },
                          child: Text(
                            last
                                ? (widget.editing
                                    ? (ar ? 'تم' : 'Done')
                                    : (ar ? 'يلا نبدأ' : 'Start'))
                                : (ar ? 'التالي' : 'Next'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (_step > 0)
                        Center(
                          child: TextButton(
                            onPressed: () => setState(() => _step -= 1),
                            child: Text(
                              ar ? 'رجوع' : 'Back',
                              style:
                                  TextStyle(fontSize: 13, color: c.secondary),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The top of the screen: the lockup large on a wash of the accent that ends
  /// in the page's own colour, so there is no seam under it.
  Widget _heroBand(AppState state, AppColors c) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            c.accent.withValues(alpha: state.dark ? 0.20 : 0.12),
            c.page,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 14, 28, 20),
          child: Center(
            child: Image.asset(
              state.dark
                  ? 'assets/header_lockup_dark.png'
                  : 'assets/header_lockup.png',
              height: 104,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _finish(AppState state) async {
    if (widget.editing) {
      Navigator.of(context).maybePop();
      return;
    }
    await state.finishOnboarding();
  }

  Widget _title(AppColors c, String text) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        color: c.text,
      ),
    );
  }

  Widget _subtitle(AppColors c, String text) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 13, height: 1.5, color: c.secondary),
    );
  }

  Widget _summary(AppColors c, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12.5, color: c.secondary)),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: c.text,
          ),
        ),
      ],
    );
  }

  Widget _bigOption(
    AppColors c,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.accent : c.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? c.accent : c.separator),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : c.text,
          ),
        ),
      ),
    );
  }

  Widget _dots(AppColors c, int step) {
    final count = _lastStep + 1;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          Container(
            width: i == step ? 22 : 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: i == step ? c.accent : c.separator,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }

  String _themeLabel(String mode, bool ar) {
    switch (mode) {
      case 'light':
        return ar ? 'فاتح' : 'Light';
      case 'dark':
        return ar ? 'غامق' : 'Dark';
      default:
        return ar ? 'زي الجهاز' : 'System';
    }
  }
}
