import 'package:flutter/material.dart';

import 'brand_icon.dart';
import 'capture_guard.dart';

import 'account_page.dart';
import 'auth_service.dart';
import 'lock_screen.dart';
import 'main.dart' show AppScope, AppState;
import 'strings.dart';
import 'subscriptions.dart';
import 'welcome_page.dart';
import 'hover.dart';
import 'background_settings.dart';
import 'support.dart';
import 'theme.dart';
import 'update_check.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.onBack, this.showLockup = true});

  final VoidCallback? onBack;

  /// The phone puts his lockup at the top of this screen. The desktop window
  /// keeps the header it has: its sidebar already carries the brand, and its
  /// layout is not to move.
  final bool showLockup;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = S(state.ar);
    final c = AppColors(state.dark);

    return Container(
      color: c.page,
      child: Column(
        children: [
          // His Settings header, Dec 20: no coloured band and no pill. The
          // lockup is the top of the screen, on the page's own background,
          // with الإعدادات under it and the way back as one plain circle.
          if (showLockup)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    SizedBox(
                      height: 56,
                      child: Stack(
                        children: [
                          Center(child: _SettingsLockup(dark: state.dark)),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: _BackCircle(
                              c: c,
                              onTap: onBack ??
                                  () => Navigator.of(context).maybePop(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.settings,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: kHeaderGradient,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              padding: const EdgeInsets.fromLTRB(8, 6, 16, 18),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    IconButton(
                      onPressed:
                          onBack ?? () => Navigator.of(context).maybePop(),
                      icon: Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.arrow_forward_rounded
                            : Icons.arrow_back_rounded,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        s.settings,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 40),
                  ],
                ),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                _GroupLabel(
                    text: state.ar ? 'الحساب' : 'Account', c: c),
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.person_rounded,
                      color: kBlue,
                      title: state.ar ? 'بيانات الحساب' : 'Account details',
                      value: state.auth.user?.email ?? '',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AccountPage()),
                      ),
                    ),
                    _Row(
                      c: c,
                      icon: Icons.lock_reset_rounded,
                      color: kAmber,
                      title: state.ar ? 'تغيير كلمة المرور' : 'Change password',
                      value: '',
                      onTap: () => _changePassword(context, state),
                    ),
                    _Row(
                      c: c,
                      icon: Icons.logout_rounded,
                      color: kRed,
                      title: state.ar ? 'تسجيل الخروج' : 'Sign out',
                      value: '',
                      onTap: () => _signOut(context, state),
                    ),
                  ],
                ),
                _GroupLabel(
                    text: state.ar ? 'الاشتراكات' : 'Subscriptions', c: c),
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.play_circle_outline_rounded,
                      color: kBlue,
                      title: state.ar ? 'الاشتراكات' : 'Subscriptions',
                      value: state.ar ? 'الكورسات والفيديوهات' : 'Courses and videos',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SubscriptionsPage(
                            ar: state.ar,
                            accountId: state.auth.user?.id ?? '',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                _GroupLabel(text: s.security, c: c),
                _Group(
                  c: c,
                  children: [
                    _SwitchRow(
                      c: c,
                      icon: Icons.fingerprint_rounded,
                      color: kBlue,
                      title: s.fingerprint,
                      value: state.lock.enabled,
                      onChanged: (v) => v
                          ? _enableLock(context, state, s)
                          : _disableLock(context, state, s),
                    ),
                    _Row(
                      c: c,
                      icon: Icons.password_rounded,
                      color: kAmber,
                      title: s.backupPasscode,
                      value: state.lock.hasPasscode ? '••••' : s.passcodeNotSet,
                      onTap: () => _changePasscode(context, state, s),
                    ),
                  ],
                ),
                _GroupLabel(text: s.generalGroup, c: c),
                _Group(
                  c: c,
                  children: [
                    // Two separate settings, each on its own row and set by
                    // its own choice. Nothing is tied to anything else.
                    _Row(
                      c: c,
                      icon: Icons.language_rounded,
                      color: kBlue,
                      title: s.language,
                      value: state.ar ? s.languageArabic : s.languageEnglish,
                      onTap: () => _pickLanguage(context, state, s, c),
                    ),
                    _Row(
                      c: c,
                      icon: Icons.palette_rounded,
                      color: const Color(0xFF5856D6),
                      title: s.appearance,
                      value: _themeName(state, s),
                      onTap: () => _pickTheme(context, state, s, c),
                    ),
                  ],
                ),
                _GroupLabel(text: s.aboutGroup, c: c),
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.info_rounded,
                      color: kBlue,
                      title: s.aboutApp,
                      value: kAppVersion,
                      onTap: () => _about(context, s, c),
                    ),
                    _Row(
                      c: c,
                      icon: Icons.system_update_alt_rounded,
                      color: kGreen,
                      title: state.ar
                          ? 'تحقق من وجود تحديث'
                          : 'Check for updates',
                      value: '',
                      onTap: () => _checkUpdate(context, state),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // The background check is a WorkManager job, and on a phone
                // that manages apps aggressively it can be delayed. This opens
                // the two screens that actually help.
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.battery_saver_rounded,
                      color: const Color(0xFFFF9F0A),
                      title: state.ar
                          ? 'الفحص في الخلفية'
                          : 'Background check',
                      onTap: () => _backgroundCheck(context, state),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // How to reach him about a problem with the tools. Near the
                // bottom, above the danger zone, which stays last.
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.support_agent_rounded,
                      color: kBlue,
                      title: state.ar ? 'تواصل مع الدعم' : 'Contact support',
                      onTap: () => Support.open(context, ar: state.ar),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Last of all, in its own group and in the warning colour:
                // deleting the account is not a setting like the others.
                _GroupLabel(
                  text: state.ar ? 'منطقة الخطر' : 'Danger zone',
                  c: c,
                  color: kRed,
                ),
                _Group(
                  c: c,
                  children: [
                    _Row(
                      c: c,
                      icon: Icons.delete_forever_rounded,
                      color: kRed,
                      title: state.ar
                          ? 'حذف الحساب نهائيًا'
                          : 'Delete account permanently',
                      value: '',
                      onTap: () => _deleteAccount(context, state),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    s.designedBy,
                    style: TextStyle(fontSize: 10.5, color: c.secondary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }



  /// What the background check is, why the phone may delay it, and the two
  /// screens that help. One line of explanation, one button, one honest note
  /// for the phones that need the note most.
  Future<void> _backgroundCheck(BuildContext context, AppState state) async {
    final ar = state.ar;
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final opened = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'الفحص في الخلفية' : 'Background check',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ar
                  ? 'التطبيق يسأل عن نسخة جديدة كل 6 ساعات، حتى وهو مقفول. '
                      'لو الموبايل بيوقف التطبيقات في الخلفية، الفحص ممكن يتأخر '
                      'لحد ما تفتح التطبيق تاني.'
                  : 'The app checks for a new version every 6 hours, even when '
                      'it is closed. If the phone stops apps in the background, '
                      'the check can be delayed until you open the app again.',
              style: TextStyle(fontSize: 12, color: c.text, height: 1.6),
            ),
            const SizedBox(height: 10),
            Text(
              ar
                  ? 'لو الموبايل Infinix أو Tecno أو itel: لازم تضيف التطبيق في '
                      'قائمة التطبيقات المحمية في إعدادات الموبايل، وده أهم سبب '
                      'إن الفحص ميوصلش.'
                  : 'On an Infinix, Tecno or itel phone: add the app to the '
                      "phone's own protected apps list. That is the single "
                      'biggest reason the check does not arrive.',
              style: TextStyle(fontSize: 12, color: c.secondary, height: 1.6),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(ar ? 'إغلاق' : 'Close',
                style: TextStyle(fontSize: 12.5, color: c.secondary)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: kBlue),
            child: Text(
              ar ? 'إعدادات البطارية' : 'Battery settings',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
    if (opened == true) {
      await openBatterySettings();
    }
  }

  /// Changes the account password: the current one is checked with Firebase
  /// first, so a wrong one changes nothing, and the answer is always spoken.
  Future<void> _changePassword(BuildContext context, AppState state) async {
    final ar = state.ar;
    final current = TextEditingController();
    final next = TextEditingController();
    final again = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'تغيير كلمة المرور' : 'Change password',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: InputDecoration(
                labelText: ar ? 'كلمة المرور الحالية' : 'Current password',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: next,
              obscureText: true,
              decoration: InputDecoration(
                labelText: ar ? 'كلمة المرور الجديدة' : 'New password',
              ),
            ),
            const SizedBox(height: 10),
            // Typed twice: a mistyped new password locks the account out of
            // its own sign-in, and there is no way back without the old one.
            TextField(
              controller: again,
              obscureText: true,
              decoration: InputDecoration(
                labelText: ar
                    ? 'تأكيد كلمة المرور الجديدة'
                    : 'Confirm the new password',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(ar ? 'تغيير كلمة المرور' : 'Change password'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (next.text.length < 6) {
      if (context.mounted) {
        _toast(
          context,
          ar
              ? 'كلمة المرور الجديدة يجب ألا تقل عن ٦ أحرف'
              : 'The new password needs 6 characters',
        );
      }
      return;
    }
    if (again.text != next.text) {
      if (context.mounted) {
        _toast(
          context,
          ar
              ? 'كلمتا المرور غير متطابقتين'
              : 'The two passwords do not match',
        );
      }
      return;
    }
    try {
      await state.auth.changePassword(
        currentPassword: current.text,
        newPassword: next.text,
      );
      if (context.mounted) {
        _toast(context, ar ? 'تم تغيير كلمة المرور' : 'Password changed');
      }
    } on AuthError catch (e) {
      if (context.mounted) _toast(context, e.message);
    } catch (_) {
      if (context.mounted) {
        _toast(context, ar ? 'تعذّر تغيير كلمة المرور الآن' : 'Could not change it now');
      }
    }
  }

  /// Looks for a newer build and says so either way: the update sheet when
  /// there is one, a short line when he is already current.
  Future<void> _checkUpdate(BuildContext context, AppState state) async {
    final ar = state.ar;
    _toast(context, ar ? 'بيدوّر على تحديث…' : 'Looking for an update…');
    final update = await findAppUpdate();
    if (!context.mounted) return;
    if (update == null) {
      _toast(context, ar ? 'إنت على آخر إصدار' : 'You are on the latest version');
      return;
    }
    await maybeShowAppUpdate(context, ar: ar);
  }

  Future<void> _signOut(BuildContext context, AppState state) async {
    final ar = state.ar;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'تسجيل الخروج؟' : 'Sign out?',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Text(
          ar
              ? 'ستعود إلى شاشة تسجيل الدخول. تبقى الأدوات متاحة دون اتصال كما هي.'
              : 'You will be back at the sign-in screen. The tools still work offline.',
          style: const TextStyle(fontSize: 12.5, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(ar ? 'خروج' : 'Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await state.auth.signOut();
  }

  Future<void> _enableLock(BuildContext context, AppState state, S s) async {
    final lock = state.lock;
    if (!lock.hasPasscode) {
      final first = await askPasscode(context, s, title: s.setPasscodeTitle);
      if (first == null || !context.mounted) return;
      final second =
          await askPasscode(context, s, title: s.confirmPasscodeTitle);
      if (second == null || !context.mounted) return;
      if (first != second) {
        _toast(context, s.passcodeMismatch);
        return;
      }
      await lock.setPasscode(first);
    }
    if (!lock.biometricsAvailable && context.mounted) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            s.noBiometricsTitle,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          content: Text(
            s.noBiometricsBody,
            style: const TextStyle(fontSize: 12.5, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.confirm),
            ),
          ],
        ),
      );
      if (proceed != true || !context.mounted) return;
    }
    await lock.enable();
    if (context.mounted) _toast(context, s.lockOnToast);
  }

  Future<void> _disableLock(BuildContext context, AppState state, S s) async {
    await state.lock.disable();
    state.unlock();
    if (context.mounted) _toast(context, s.lockOffToast);
  }

  Future<void> _changePasscode(
      BuildContext context, AppState state, S s) async {
    final first = await askPasscode(context, s, title: s.setPasscodeTitle);
    if (first == null || !context.mounted) return;
    final second = await askPasscode(context, s, title: s.confirmPasscodeTitle);
    if (second == null || !context.mounted) return;
    if (first != second) {
      _toast(context, s.passcodeMismatch);
      return;
    }
    await state.lock.setPasscode(first);
    if (context.mounted) _toast(context, s.lockOnToast);
  }

  /// Deletes the account: a warning he has to read, a second confirmation he
  /// has to press, and for a password account his password, because Firebase
  /// only allows this right after a sign-in.
  Future<void> _deleteAccount(BuildContext context, AppState state) async {
    final ar = state.ar;
    final first = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: kRed, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ar ? 'حذف الحساب نهائيًا؟' : 'Delete the account for good?',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(
          ar
              ? 'سيُحذف حسابك نهائيًا: الاسم والبريد ورقم الهاتف والمفضلة المرتبطة بالحساب. لا يمكن التراجع، وستعود إلى شاشة تسجيل الدخول.'
              : 'Your account goes for good: name, email, mobile and the favourites kept with it. This cannot be undone, and you will be back at the sign-in screen.',
          style: const TextStyle(fontSize: 12.5, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              ar ? 'متابعة' : 'Continue',
              style: const TextStyle(color: kRed, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    if (first != true || !context.mounted) return;

    final password = TextEditingController();
    final second = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'تأكيد أخير' : 'Last confirmation',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ar
                  ? 'دوس "حذف نهائي" وهنمسح الحساب. لو داخل بالباسورد اكتبه هنا.'
                  : 'Press "Delete for good" and the account is removed. Enter your password if you sign in with one.',
              style: const TextStyle(fontSize: 12.5, height: 1.6),
            ),
            if (!state.auth.googleAccount) ...[
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: true,
                decoration: InputDecoration(
                  hintText: ar ? 'الباسورد الحالي' : 'Current password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kRed),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(ar ? 'حذف نهائي' : 'Delete for good'),
          ),
        ],
      ),
    );
    if (second != true || !context.mounted) return;

    try {
      await state.auth.deleteAccount(password: password.text);
      if (context.mounted) {
        _toast(context, ar ? 'اتمسح الحساب' : 'The account was deleted');
      }
    } on AuthError catch (e) {
      if (context.mounted) _toast(context, e.message);
    } catch (_) {
      if (context.mounted) {
        _toast(context, ar ? 'تعذّر حذف الحساب الآن' : 'Could not delete the account now');
      }
    }
  }

  String _themeName(AppState state, S s) {
    switch (state.themeMode) {
      case 'light':
        return s.ar ? 'فاتح' : 'Light';
      case 'dark':
        return s.ar ? 'غامق' : 'Dark';
      default:
        return s.ar ? 'زي الجهاز' : 'System';
    }
  }

  /// One setting, one choice: the options with the current one marked.
  Future<int?> _choose(
    BuildContext context,
    String title,
    List<String> options,
    int current,
    AppColors c,
  ) {
    return showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          title,
          style:
              TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.text),
        ),
        children: [
          for (var i = 0; i < options.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(i),
              child: Row(
                children: [
                  Icon(
                    i == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: i == current ? c.accent : c.secondary,
                  ),
                  const SizedBox(width: 10),
                  Text(options[i],
                      style: TextStyle(fontSize: 13.5, color: c.text)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pickLanguage(
      BuildContext context, AppState state, S s, AppColors c) async {
    final picked = await _choose(
      context,
      s.language,
      [s.languageArabic, s.languageEnglish],
      state.ar ? 0 : 1,
      c,
    );
    if (picked == null) return;
    await state.setLang(picked == 0);
  }

  Future<void> _pickTheme(
      BuildContext context, AppState state, S s, AppColors c) async {
    const modes = ['system', 'light', 'dark'];
    final picked = await _choose(
      context,
      s.appearance,
      [s.ar ? 'زي الجهاز' : 'System', s.ar ? 'فاتح' : 'Light', s.ar ? 'غامق' : 'Dark'],
      modes.indexOf(state.themeMode).clamp(0, 2),
      c,
    );
    if (picked == null) return;
    await state.setThemeMode(modes[picked]);
  }

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  /// About shows the app's own icon for the theme it was opened in, the name,
  /// and the version this build was made from.
  void _about(BuildContext context, S s, AppColors c) {
    final version = kAppVersion == '0.0.0' ? '' : kAppVersion;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The icon's plate is nearly white, so on a white card it needs
            // its own edge: a soft shadow keeps it visible in both themes.
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset(BrandIcon.png, width: 96, height: 96),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'M. Shaban',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.ar
                  ? 'تطبيق أدوات هندسية — أدواتك في مكان واحد.'
                  : 'An engineering tools app — your tools in one place.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.6, color: c.secondary),
            ),
            if (version.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '${s.ar ? 'الإصدار' : 'Version'} $version',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.secondary,
                ),
              ),
            ],
            // What Windows itself holds for this window, not what the app
            // hopes: the runner reads the value back after setting it.
            FutureBuilder<CaptureStatus?>(
              future: captureStatus(),
              builder: (context, snapshot) {
                final status = snapshot.data;
                if (status == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    status.label(s.ar),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11.5, color: c.secondary),
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

}

/// His lockup as the header itself: the same drawing the phone header
/// carries, at its natural size on the page's own background - the light art
/// on the light page, the light-on-dark art on the dark one. No band, no
/// plate, nothing behind it.
class _SettingsLockup extends StatelessWidget {
  const _SettingsLockup({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      dark ? 'assets/header_lockup_dark.png' : 'assets/header_lockup.png',
      width: 148,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// The way back, in the same circle language as the tool bar: one plain
/// circle on the page, no band behind it.
class _BackCircle extends StatelessWidget {
  const _BackCircle({required this.c, required this.onTap});

  final AppColors c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: c.card,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(
            Directionality.of(context) == TextDirection.rtl
                ? Icons.arrow_forward_rounded
                : Icons.arrow_back_rounded,
            size: 20,
            color: c.text,
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel({required this.text, required this.c, this.color});

  final String text;
  final AppColors c;

  /// A warning group says so in its own colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color ?? c.secondary,
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children, required this.c});

  final List<Widget> children;
  final AppColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                color: c.separator,
                indent: 52,
                endIndent: 12,
              ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.c,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.value,
  });

  final AppColors c;
  final IconData icon;
  final Color color;
  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Hover(
      radius: 11,
      shadow: false,
      child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.text,
                ),
              ),
            ),
            if (value != null)
              Text(
                value!,
                style: TextStyle(fontSize: 11.5, color: c.secondary),
              ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.secondary),
          ],
        ),
      ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.c,
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final AppColors c;
  final IconData icon;
  final Color color;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 10, 6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.white,
              activeTrackColor: kBlue,
            ),
          ),
        ],
      ),
    );
  }
}
