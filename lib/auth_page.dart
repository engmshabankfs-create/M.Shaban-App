import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth_service.dart';
import 'main.dart' show AppScope;
import 'theme.dart';

/// A name in letters, Arabic or English, with spaces and hyphens and nothing
/// else: no digits, no symbols. The first character has to be a letter.
final RegExp personName = RegExp(r'^[A-Za-z\u0600-\u06FF][A-Za-z\u0600-\u06FF \-]*$');

/// How many words a name has: the pieces between the spaces, with a piece
/// that is only a hyphen not counted. A hyphen inside a word does not split
/// it, so «عبد-الرحمن محمد» is two words.
int personNameWords(String raw) => raw
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.replaceAll('-', '').isNotEmpty)
    .length;

/// Whether [raw] is a name the account can use: [personName]'s letters, and at
/// least two words of them - a first name and a family name. One word used to
/// be enough, and one word is not a name he can be reached by.
bool isPersonName(String raw) =>
    personName.hasMatch(raw.trim()) && personNameWords(raw) >= 2;

/// A mobile number as it is written: digits, with spaces between them to make
/// it readable, and an optional leading + for the country code. Nothing else -
/// no letters, no symbols.
final RegExp mobileNumber = RegExp(r'^\+?[0-9 ]+$');

/// Whether [raw] is a mobile number: [mobileNumber]'s shape, and between eight
/// and fifteen digits once the spaces are counted out, which is the range a
/// number is written in anywhere. The field used to take anything at all.
bool isMobileNumber(String raw) {
  final text = raw.trim();
  if (!mobileNumber.hasMatch(text)) return false;
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.length >= 8 && digits.length <= 15;
}

/// The account screen: his email and password, with his name and mobile kept
/// with the account. The same page serves a new account and an existing one.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _signUp = true;
  bool _busy = false;
  bool _hidden = true;
  String? _error;
  String? _errorCode;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ar = AppScope.of(context).ar;
    if (_busy) return;
    // Every field of a new account is required, and each one says which it is:
    // a sign-up with any of them missing is not a sign-up.
    if (_signUp) {
      if (_name.text.trim().isEmpty) {
        setState(() => _error = ar
            ? 'اكتب اسمك الأول واسم العائلة'
            : 'Write your first and last name');
        return;
      }
      if (_email.text.trim().isEmpty) {
        setState(() => _error = ar ? 'اكتب إيميلك' : 'Write your email');
        return;
      }
      // The mobile is part of the account: it is how he is reached, and it is
      // shown on the account screen.
      if (_phone.text.trim().isEmpty) {
        setState(() => _error = ar ? 'اكتب رقم موبايلك' : 'Write your mobile number');
        return;
      }
      if (_password.text.isEmpty) {
        setState(() => _error = ar ? 'اكتب كلمة المرور' : 'Write your password');
        return;
      }
    } else if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = ar ? 'اكتب الإيميل والباسورد' : 'Enter email and password');
      return;
    }
    if (_signUp && !isMobileNumber(_phone.text)) {
      setState(() => _error = ar
          ? 'اكتب رقم موبايل صحيح'
          : 'Write a valid mobile number');
      return;
    }
    if (_signUp && !personName.hasMatch(_name.text.trim())) {
      setState(() => _error = ar
          ? 'اكتب الاسم بحروف عربي أو إنجليزي (حروف ومسافات وشرطة بس)'
          : 'Write the name in letters, Arabic or English (letters, spaces and hyphens only)');
      return;
    }
    if (_signUp && personNameWords(_name.text) < 2) {
      setState(() => _error = ar
          ? 'اكتب الاسم الأول واسم العائلة'
          : 'Write your first and last name');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_signUp) {
        await widget.auth.signUp(
          email: _email.text,
          password: _password.text,
          name: _name.text,
          phone: _phone.text,
        );
      } else {
        await widget.auth.signIn(
          email: _email.text,
          password: _password.text,
        );
      }
    } on AuthError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.text(ar);
          _errorCode = e.code;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = ar ? 'حدثت مشكلة، يُرجى المحاولة مرة أخرى' : 'Something went wrong');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Google's own account picker, then the same session as any other sign-in.
  /// A closed picker is not an error: he just changed his mind.
  Future<void> _google() async {
    final ar = AppScope.of(context).ar;
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.signInWithGoogle();
    } on AuthError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.text(ar).isEmpty ? null : e.text(ar);
          _errorCode = e.code;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = ar ? 'حدثت مشكلة، يُرجى المحاولة مرة أخرى' : 'Something went wrong');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sends the reset email and says so, whatever the answer.
  Future<void> _forgot() async {
    final ar = AppScope.of(context).ar;
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = ar ? 'اكتب الإيميل الأول' : 'Enter your email first');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.sendPasswordReset(email);
      if (mounted) {
        setState(() => _error = ar
            ? 'بعتنالك إيميل فيه رابط تغيير الباسورد على $email'
            : 'A reset link is on its way to $email');
      }
    } on AuthError catch (e) {
      if (mounted) {
        setState(() {
          _error = e.text(ar);
          _errorCode = e.code;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            ar ? 'تعذّر إرسال البريد الآن' : 'Could not send the email now');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ar = state.ar;
    final c = AppColors(state.dark);

    return Scaffold(
      backgroundColor: c.page,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: Image.asset('assets/logo.png', width: 84, height: 84),
                ),
                const SizedBox(height: 16),
                Text(
                  _signUp
                      ? (ar ? 'مرحبًا بك' : 'Welcome')
                      : (ar ? 'تسجيل الدخول' : 'Sign in'),
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _signUp
                      ? (ar
                          ? 'سجّل حسابك لتبقى أدواتك معك على أي جهاز'
                          : 'Create your account and your tools stay with you on any device')
                      : (ar ? 'أهلاً بيك تاني' : 'Welcome back'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.secondary),
                ),
                const SizedBox(height: 22),
                if (_signUp) ...[
                  _field(
                    c: c,
                    controller: _name,
                    hint: ar ? 'الاسم' : 'Name',
                    icon: Icons.person_outline_rounded,
                    keyboard: TextInputType.name,
                  ),
                  const SizedBox(height: 12),
                  _field(
                    c: c,
                    controller: _phone,
                    hint: ar ? 'الموبايل' : 'Mobile',
                    icon: Icons.phone_outlined,
                    keyboard: TextInputType.phone,
                  ),
                  const SizedBox(height: 12),
                ],
                _field(
                  c: c,
                  controller: _email,
                  hint: ar ? 'الإيميل' : 'Email',
                  icon: Icons.mail_outline_rounded,
                  keyboard: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                _field(
                  c: c,
                  controller: _password,
                  hint: ar ? 'الباسورد' : 'Password',
                  icon: Icons.lock_outline_rounded,
                  obscure: _hidden,
                  trailing: IconButton(
                    onPressed: () => setState(() => _hidden = !_hidden),
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                      color: c.secondary,
                    ),
                  ),
                ),
                if (_error != null || widget.auth.accountGone) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error ??
                        (ar
                            ? 'الحساب ده مش موجود'
                            : 'This account no longer exists'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: kRed),
                  ),
                  if (_errorCode == 'ACCOUNT_DISABLED' ||
                      _errorCode == 'DEVICE_LIMIT') ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/201094517814'),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.support_agent_rounded, size: 18),
                      label: Text(ar ? 'كلّم المهندس محمد' : 'Contact M. Shaban'),
                    ),
                  ],
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: kBlue,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(
                            _signUp
                                ? (ar ? 'إنشاء الحساب' : 'Create account')
                                : (ar ? 'دخول' : 'Sign in'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                // Google on both platforms: the phone's own account picker on
                // Android, the browser and a loopback port on Windows.
                ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: _busy ? null : _google,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: c.separator),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFF4285F4),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'G',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            ar ? 'الدخول بحساب جوجل' : 'Continue with Google',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!_signUp)
                  TextButton(
                    onPressed: _busy ? null : _forgot,
                    child: Text(
                      ar ? 'نسيت الباسورد؟' : 'Forgot your password?',
                      style: TextStyle(fontSize: 12, color: c.secondary),
                    ),
                  ),
                const SizedBox(height: 8),
                // One way in and one way back, both in the same place under
                // the button: no hunting at the bottom of the screen.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _signUp
                          ? (ar ? 'عندك حساب؟' : 'Already have an account?')
                          : (ar ? 'معندكش حساب؟' : 'No account yet?'),
                      style: TextStyle(fontSize: 12.5, color: c.secondary),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _signUp = !_signUp;
                                _error = null;
                              }),
                      child: Text(
                        _signUp
                            ? (ar ? 'تسجيل الدخول' : 'Sign in')
                            : (ar ? 'إنشاء حساب' : 'Create one'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: c.accent,
                        ),
                      ),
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

  Widget _field({
    required AppColors c,
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboard,
    bool obscure = false,
    Widget? trailing,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: obscure,
      style: TextStyle(fontSize: 13.5, color: c.text),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 13, color: c.secondary),
        prefixIcon: Icon(icon, size: 19, color: c.secondary),
        suffixIcon: trailing,
        filled: true,
        fillColor: c.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: c.separator),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: c.accent, width: 1.4),
        ),
      ),
    );
  }
}
