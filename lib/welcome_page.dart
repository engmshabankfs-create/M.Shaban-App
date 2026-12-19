import 'package:flutter/material.dart';

import 'main.dart' show AppScope, AppState;
import 'theme.dart';

/// The first thing a new install shows: the two choices the app needs from him
/// before it can look right - the language it speaks and how it looks. One
/// screen, one button, saved on the device so it never asks again. The same
/// screen opens from settings, where the button reads "Done" instead.
class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, this.editing = false});

  /// True when it was opened from settings: the heading changes and the
  /// button closes the screen instead of moving on.
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ar = state.ar;
    final c = AppColors(state.dark);
    final lockup = Image.asset(
      state.dark ? 'assets/header_lockup_dark.png' : 'assets/header_lockup.png',
      height: 92,
      fit: BoxFit.contain,
    );

    return Scaffold(
      backgroundColor: c.page,
      appBar: editing
          ? AppBar(
              backgroundColor: c.page,
              elevation: 0,
              foregroundColor: c.text,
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
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: lockup),
                  const SizedBox(height: 22),
                  Text(
                    editing
                        ? (ar ? 'اختار اللي يريحك' : 'Pick what suits you')
                        : (ar ? 'أهلًا بيك' : 'Welcome'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    editing
                        ? (ar
                            ? 'تقدر تغيّر اللغة والمظهر في أي وقت من هنا'
                            : 'You can change the language and look any time')
                        : (ar
                            ? 'اختار اللغة والمظهر، والباقي جاهز'
                            : 'Choose your language and look, the rest is ready'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: c.secondary),
                  ),
                  const SizedBox(height: 26),
                  _Card(
                    c: c,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Label(text: ar ? 'اللغة' : 'Language', c: c),
                        const SizedBox(height: 10),
                        _Choice(
                          c: c,
                          options: [
                            _Option('العربية', state.ar, () => state.setLang(true)),
                            _Option('English', !state.ar, () => state.setLang(false)),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _Label(text: ar ? 'المظهر' : 'Appearance', c: c),
                        const SizedBox(height: 10),
                        _Choice(
                          c: c,
                          options: [
                            _Option(
                              ar ? 'فاتح' : 'Light',
                              state.themeMode == 'light',
                              () => state.setThemeMode('light'),
                            ),
                            _Option(
                              ar ? 'غامق' : 'Dark',
                              state.themeMode == 'dark',
                              () => state.setThemeMode('dark'),
                            ),
                            _Option(
                              ar ? 'زي الجهاز' : 'System',
                              state.themeMode == 'system',
                              () => state.setThemeMode('system'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: c.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () async {
                        if (editing) {
                          Navigator.of(context).maybePop();
                          return;
                        }
                        await state.finishOnboarding();
                      },
                      child: Text(
                        editing
                            ? (ar ? 'تم' : 'Done')
                            : (ar ? 'يلا نبدأ' : 'Continue'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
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

class _Card extends StatelessWidget {
  const _Card({required this.c, required this.child});

  final AppColors c;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.separator),
      ),
      child: child,
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text, required this.c});

  final String text;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: c.secondary,
      ),
    );
  }
}

class _Option {
  const _Option(this.label, this.selected, this.onTap);

  final String label;
  final bool selected;
  final VoidCallback onTap;
}

/// One row of choices: the chosen one is filled with the accent, the others
/// keep the page behind them, so the pick is obvious at a glance.
class _Choice extends StatelessWidget {
  const _Choice({required this.c, required this.options});

  final AppColors c;
  final List<_Option> options;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < options.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: options[i].onTap,
              child: Container(
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: options[i].selected ? c.accent : c.page,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: options[i].selected ? c.accent : c.separator,
                  ),
                ),
                child: Text(
                  options[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: options[i].selected ? Colors.white : c.text,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
