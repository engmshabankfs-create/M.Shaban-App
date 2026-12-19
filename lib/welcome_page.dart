import 'package:flutter/material.dart';

import 'main.dart' show AppScope, AppState;
import 'theme.dart';

/// How the first-run screen is drawn. The content and the behaviour are the
/// same in all three; only the shape changes, so the one he picks can be the
/// only one left in the build.
enum WelcomeStyle {
  /// One centred card with both questions on it.
  card,

  /// The lockup large at the top, the choices near the bottom.
  hero,

  /// One question per screen, with a dot for each step.
  stepped,
}

/// The first thing a new install shows: the two choices the app needs from him
/// before it can look right - the language it speaks and how it looks. The
/// answers are saved on the device, so it never asks again. The same screen
/// opens from settings, where the button reads "Done" instead.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    this.editing = false,
    this.style = WelcomeStyle.card,
  });

  /// True when it was opened from settings: the heading changes and the
  /// button closes the screen instead of moving on.
  final bool editing;

  final WelcomeStyle style;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  /// Only the stepped shape uses this: 0 asks the language, 1 the look, 2 is
  /// the last word before the app opens.
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors(state.dark);
    final ar = state.ar;

    Widget body;
    switch (widget.style) {
      case WelcomeStyle.hero:
        body = _hero(state, c, ar);
      case WelcomeStyle.stepped:
        body = _stepped(state, c, ar);
      case WelcomeStyle.card:
        body = _card(state, c, ar);
    }

    return Scaffold(
      backgroundColor: c.page,
      appBar: widget.editing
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
      body: SafeArea(child: body),
    );
  }

  // ---------------------------------------------------------------- shapes

  Widget _card(AppState state, AppColors c, bool ar) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _lockup(state, 92)),
              const SizedBox(height: 20),
              _title(c, ar, widget.editing ? _editTitle(ar) : _welcomeTitle(ar)),
              const SizedBox(height: 6),
              _subtitle(
                c,
                widget.editing ? _editBody(ar) : _welcomeBody(ar),
              ),
              const SizedBox(height: 24),
              _Card(
                c: c,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label(c, ar ? 'اللغة' : 'Language', Icons.language_rounded),
                    const SizedBox(height: 10),
                    _Choice(
                      c: c,
                      options: [
                        _Option('العربية', state.ar,
                            () => state.setLang(true)),
                        _Option('English', !state.ar,
                            () => state.setLang(false)),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _label(c, ar ? 'المظهر' : 'Appearance',
                        Icons.contrast_rounded),
                    const SizedBox(height: 10),
                    _Choice(
                      c: c,
                      options: _themeOptions(state, ar),
                    ),
                    const SizedBox(height: 10),
                    _hint(
                      c,
                      ar
                          ? '«زي الجهاز» معناها التطبيق يمشي على وضع الموبايل'
                          : '"System" means the app follows the phone',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _button(state, ar,
                  widget.editing ? _doneLabel(ar) : _startLabel(ar)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero(AppState state, AppColors c, bool ar) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          children: [
            // The lockup gets the top of the screen and its own air, with a
            // soft plate behind it so it reads as one piece.
            Expanded(
              flex: 5,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      c.accent.withValues(alpha: state.dark ? 0.18 : 0.10),
                      c.page,
                    ],
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 34),
                    child: _lockup(state, 132),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 6,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _title(c, ar,
                        widget.editing ? _editTitle(ar) : _welcomeTitle(ar)),
                    const SizedBox(height: 6),
                    _subtitle(c,
                        widget.editing ? _editBody(ar) : _welcomeBody(ar)),
                    const Spacer(),
                    _label(c, ar ? 'اللغة' : 'Language', Icons.language_rounded),
                    const SizedBox(height: 8),
                    _Choice(
                      c: c,
                      height: 52,
                      options: [
                        _Option('العربية', state.ar,
                            () => state.setLang(true)),
                        _Option('English', !state.ar,
                            () => state.setLang(false)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _label(c, ar ? 'المظهر' : 'Appearance',
                        Icons.contrast_rounded),
                    const SizedBox(height: 8),
                    _Choice(
                      c: c,
                      height: 52,
                      options: _themeOptions(state, ar),
                    ),
                    const SizedBox(height: 18),
                    _button(
                      state,
                      ar,
                      widget.editing ? _doneLabel(ar) : _startLabel(ar),
                      height: 54,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepped(AppState state, AppColors c, bool ar) {
    final step = widget.editing ? _step.clamp(0, 1) : _step;
    final last = step >= 2;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(child: _lockup(state, 78)),
              const SizedBox(height: 26),
              _dots(c, step),
              const SizedBox(height: 26),
              if (step == 0) ...[
                _title(c, ar, ar ? 'اختار اللغة' : 'Choose your language'),
                const SizedBox(height: 6),
                _subtitle(
                  c,
                  ar
                      ? 'التطبيق هيكلمك باللغة اللي تختارها'
                      : 'The app will speak the language you pick',
                ),
                const SizedBox(height: 24),
                _bigOption(c, 'العربية', state.ar, () => state.setLang(true)),
                const SizedBox(height: 10),
                _bigOption(c, 'English', !state.ar, () => state.setLang(false)),
              ] else if (step == 1) ...[
                _title(c, ar, ar ? 'اختار المظهر' : 'Choose the look'),
                const SizedBox(height: 6),
                _subtitle(
                  c,
                  ar
                      ? 'تقدر تغيّرها في أي وقت من الإعدادات'
                      : 'You can change it any time in settings',
                ),
                const SizedBox(height: 24),
                for (final o in _themeOptions(state, ar)) ...[
                  _bigOption(c, o.label, o.selected, o.onTap),
                  const SizedBox(height: 10),
                ],
              ] else ...[
                _title(c, ar, ar ? 'كل حاجة جاهزة' : 'All set'),
                const SizedBox(height: 6),
                _subtitle(
                  c,
                  ar
                      ? 'دوس ابدأ وادخل على أدواتك'
                      : 'Tap start and your tools are ready',
                ),
                const SizedBox(height: 22),
                _Card(
                  c: c,
                  child: Column(
                    children: [
                      _summary(
                        c,
                        ar ? 'اللغة' : 'Language',
                        state.ar ? 'العربية' : 'English',
                      ),
                      const SizedBox(height: 10),
                      _summary(c, ar ? 'المظهر' : 'Appearance',
                          _themeLabel(state.themeMode, ar)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 26),
              _button(
                state,
                ar,
                last
                    ? (widget.editing ? _doneLabel(ar) : _startLabel(ar))
                    : (ar ? 'التالي' : 'Next'),
                onPressed: () {
                  if (!last) {
                    setState(() => _step = step + 1);
                    return;
                  }
                  _finish(state);
                },
              ),
              if (step > 0)
                Center(
                  child: TextButton(
                    onPressed: () => setState(() => _step = step - 1),
                    child: Text(
                      ar ? 'رجوع' : 'Back',
                      style: TextStyle(fontSize: 13, color: c.secondary),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- pieces

  Widget _lockup(AppState state, double height) {
    return Image.asset(
      state.dark ? 'assets/header_lockup_dark.png' : 'assets/header_lockup.png',
      height: height,
      fit: BoxFit.contain,
    );
  }

  Widget _title(AppColors c, bool ar, String text) {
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

  Widget _label(AppColors c, String text, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 15, color: c.secondary),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: c.secondary,
          ),
        ),
      ],
    );
  }

  Widget _hint(AppColors c, String text) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 10.5, color: c.secondary),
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

  List<_Option> _themeOptions(AppState state, bool ar) => [
        _Option(ar ? 'فاتح' : 'Light', state.themeMode == 'light',
            () => state.setThemeMode('light')),
        _Option(ar ? 'غامق' : 'Dark', state.themeMode == 'dark',
            () => state.setThemeMode('dark')),
        _Option(ar ? 'زي الجهاز' : 'System', state.themeMode == 'system',
            () => state.setThemeMode('system')),
      ];

  Widget _button(
    AppState state,
    bool ar,
    String label, {
    double height = 52,
    VoidCallback? onPressed,
  }) {
    final c = AppColors(state.dark);
    return SizedBox(
      height: height,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        onPressed: onPressed ?? () => _finish(state),
        child: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++)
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

  String _welcomeTitle(bool ar) => ar ? 'أهلًا بيك' : 'Welcome';
  String _welcomeBody(bool ar) => ar
      ? 'اختار اللغة والمظهر، والباقي جاهز'
      : 'Choose your language and look, the rest is ready';
  String _editTitle(bool ar) => ar ? 'اختار اللي يريحك' : 'Pick what suits you';
  String _editBody(bool ar) => ar
      ? 'تقدر تغيّر اللغة والمظهر في أي وقت من هنا'
      : 'You can change the language and look any time';
  String _startLabel(bool ar) => ar ? 'يلا نبدأ' : 'Continue';
  String _doneLabel(bool ar) => ar ? 'تم' : 'Done';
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

class _Option {
  const _Option(this.label, this.selected, this.onTap);

  final String label;
  final bool selected;
  final VoidCallback onTap;
}

/// One row of choices: the chosen one is filled with the accent, the others
/// keep the page behind them, so the pick is obvious at a glance.
class _Choice extends StatelessWidget {
  const _Choice({required this.c, required this.options, this.height = 44});

  final AppColors c;
  final List<_Option> options;
  final double height;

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
                height: height,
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
