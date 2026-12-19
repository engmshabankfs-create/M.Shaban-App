import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'main.dart' show AppScope, AppState;
import 'theme.dart';

/// The account screen. Its picture is the one the account provider has, and
/// when there is none it is the plain person mark: there is no picture picker.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ar = state.ar;
    final c = AppColors(state.dark);
    final user = state.auth.user;

    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
        title: Text(
          ar ? 'الحساب' : 'Account',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.text,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Center(
            child: AccountAvatar(
              photo: user?.photo,
              name: user?.name,
              size: 96,
              background: c.card,
              border: c.separator,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            (user?.name.isNotEmpty ?? false) ? user!.name : (user?.email ?? ''),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            user?.email ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.secondary),
          ),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.separator),
            ),
            child: Column(
              children: [
                _line(context, Icons.mail_outline_rounded, ar ? 'الإيميل' : 'Email',
                    user?.email ?? '', c),
                Divider(height: 1, color: c.separator),
                // The mobile can be added or changed here, because a Google
                // account arrives without one.
                InkWell(
                  onTap: () => _editPhone(context, state, ar),
                  child: _line(
                    context,
                    Icons.phone_outlined,
                    ar ? 'الموبايل' : 'Mobile',
                    user?.phone.isNotEmpty == true
                        ? user!.phone
                        : (ar ? 'أضف رقم' : 'Add a number'),
                    c,
                    trailing: Icon(Icons.edit_outlined, size: 16, color: c.secondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: () => _signOut(context, state),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(ar ? 'تسجيل الخروج' : 'Sign out',
                  style: const TextStyle(fontSize: 13.5)),
              style: FilledButton.styleFrom(
                backgroundColor: kRed,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Asks for the mobile number and saves it with the account.
  Future<void> _editPhone(BuildContext context, AppState state, bool ar) async {
    final controller =
        TextEditingController(text: state.auth.user?.phone ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'رقم الموبايل' : 'Mobile number',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          autofocus: true,
          decoration: InputDecoration(
            hintText: ar ? '01xxxxxxxxx' : '01xxxxxxxxx',
            prefixIcon: const Icon(Icons.phone_outlined, size: 19),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(ar ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    if (value == null || !context.mounted) return;
    try {
      await state.auth.updatePhone(value);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ar ? 'مش قادر أحفظ الرقم' : 'Could not save the number')),
        );
      }
    }
  }

  Widget _line(BuildContext context, IconData icon, String label, String value,
      AppColors c, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        children: [
          Icon(icon, size: 18, color: c.secondary),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 12.5, color: c.secondary)),
          const SizedBox(width: 14),
          // The whole address, on one line where it fits and two where it
          // does not, instead of being cut in the middle of the name.
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: c.text),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing,
          ],
        ],
      ),
    );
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
              ? 'هترجع لشاشة تسجيل الدخول. الأدوات شغالة أوفلاين زي ما هي.'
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
    if (context.mounted) Navigator.of(context).pop();
    await state.auth.signOut();
  }
}

/// The one avatar used everywhere: the provider's picture, or the plain person
/// mark when the account has none.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    required this.photo,
    required this.name,
    required this.size,
    required this.background,
    required this.border,
  });

  final String? photo;
  final String? name;
  final double size;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final has = photo != null && photo!.isNotEmpty;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: has
          ? Image.network(
              photo!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _person(size),
            )
          : _person(size),
    );
  }

  Widget _person(double size) => Icon(
        Icons.person,
        size: size * 0.62,
        color: const Color(0xFF9A9A9F),
      );
}
