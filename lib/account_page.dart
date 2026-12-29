import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'auth_service.dart';
import 'avatar.dart';
import 'main.dart' show AppScope, AppState;
import 'theme.dart';

/// The account screen. Its picture is the one he picked, or the account
/// provider's, and when there is neither it is the plain person mark. Tapping
/// the picture changes it.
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
        automaticallyImplyLeading: false,
        // The way back sits on the end the language reads towards - far left
        // in Arabic, far right in English - not left to the bar's automatic
        // leading, which follows the text direction and put it on the right
        // in Arabic. The empty leading keeps the title where it was.
        leading: const SizedBox.shrink(),
        actions: [PageBack(color: c.text)],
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
            child: InkWell(
              onTap: () => _changePhoto(context, state, ar),
              customBorder: const CircleBorder(),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AccountAvatar(
                    photo: user?.photo,
                    name: user?.name,
                    size: 96,
                    background: c.card,
                    border: c.separator,
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: kBlue,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.page, width: 2),
                      ),
                      child: const Icon(
                        Icons.photo_camera_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              onPressed: () => _changePhoto(context, state, ar),
              child: Text(
                ar ? 'تغيير الصورة' : 'Change picture',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          // The name is part of the account, so it can be changed here and
          // follows him to the other devices.
          InkWell(
            onTap: () => _editName(context, state, ar),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    (user?.name.isNotEmpty ?? false)
                        ? user!.name
                        : (user?.email ?? ''),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.edit_outlined, size: 15, color: c.secondary),
                ],
              ),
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
                InkWell(
                  onTap: () => _editEmail(context, state, ar),
                  child: _line(
                    context,
                    Icons.mail_outline_rounded,
                    ar ? 'الإيميل' : 'Email',
                    user?.email ?? '',
                    c,
                    trailing: Icon(Icons.edit_outlined, size: 16, color: c.secondary),
                  ),
                ),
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
                    valueDirection: user?.phone.isNotEmpty == true
                        ? TextDirection.ltr
                        : null,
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

  /// Changes the name on the account.
  Future<void> _editName(BuildContext context, AppState state, bool ar) async {
    final controller = TextEditingController(text: state.auth.user?.name ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'الاسم' : 'Name',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: ar ? 'الاسم' : 'Your name',
            prefixIcon: const Icon(Icons.person_outline_rounded, size: 19),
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
    if (value == null || value.isEmpty || !context.mounted) return;
    try {
      await state.auth.updateName(value);
      if (context.mounted) _toast(context, ar ? 'تم تحديث الاسم' : 'Name updated');
    } on AuthError catch (e) {
      if (context.mounted) _toast(context, e.text(ar));
    } catch (_) {
      if (context.mounted) _toast(context, ar ? 'تعذّر تحديث الاسم' : 'Could not update the name');
    }
  }

  /// Changes the address. The password is asked for because Firebase only
  /// allows this change right after a sign-in, and the new address gets a
  /// confirmation link.
  Future<void> _editEmail(BuildContext context, AppState state, bool ar) async {
    if (state.auth.googleAccount) {
      _toast(
        context,
        ar
            ? 'الإيميل مربوط بحساب جوجل — بيتغيّر من حساب جوجل نفسه'
            : 'The address belongs to your Google account — change it there',
      );
      return;
    }
    final email = TextEditingController(text: state.auth.user?.email ?? '');
    final password = TextEditingController();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          ar ? 'تغيير الإيميل' : 'Change email',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: email,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                hintText: 'name@example.com',
                prefixIcon: const Icon(Icons.mail_outline_rounded, size: 19),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: password,
              obscureText: true,
              decoration: InputDecoration(
                hintText: ar ? 'الباسورد الحالي' : 'Current password',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(ar ? 'إلغاء' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext)
                .pop([email.text.trim(), password.text]),
            child: Text(ar ? 'حفظ' : 'Save'),
          ),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await state.auth.updateEmail(newEmail: result[0], password: result[1]);
      if (context.mounted) {
        _toast(
          context,
          ar
              ? 'تم تحديث الإيميل — بعتنالك رابط تأكيد على العنوان الجديد'
              : 'Email updated — a confirmation link is on its way',
        );
      }
    } on AuthError catch (e) {
      if (context.mounted) _toast(context, e.text(ar));
    } catch (_) {
      if (context.mounted) {
        _toast(context, ar ? 'تعذّر تحديث البريد الإلكتروني' : 'Could not update the email');
      }
    }
  }

  void _toast(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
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
          SnackBar(content: Text(ar ? 'تعذّر حفظ رقم الهاتف' : 'Could not save the number')),
        );
      }
    }
  }

  Widget _line(BuildContext context, IconData icon, String label, String value,
      AppColors c, {Widget? trailing, TextDirection? valueDirection}) {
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
              // A number is written left to right in every language: inside an
              // Arabic row the plus went to the wrong end of it.
              textDirection: valueDirection,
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
    if (context.mounted) Navigator.of(context).pop();
    await state.auth.signOut();
  }
}

/// Picks a picture from his device, or removes the one he picked. The picture
/// is kept on this device and shown at once in the header and here.
Future<void> _changePhoto(BuildContext context, AppState state, bool ar) async {
  final picked = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors(state.dark).card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheet) {
      final c = AppColors(state.dark);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: c.text),
              title: Text(
                ar ? 'اختيار صورة من الجهاز' : 'Choose a picture',
                style: TextStyle(color: c.text, fontSize: 14),
              ),
              onTap: () => Navigator.of(sheet).pop('pick'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: c.text),
              title: Text(
                ar ? 'إزالة الصورة' : 'Remove picture',
                style: TextStyle(color: c.text, fontSize: 14),
              ),
              onTap: () => Navigator.of(sheet).pop('clear'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      );
    },
  );
  if (picked == null) return;
  if (picked == 'clear') {
    await state.auth.setAvatar(null);
    return;
  }
  try {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 640,
      maxHeight: 640,
      imageQuality: 85,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final url = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    await state.auth.setAvatar(url);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ar ? 'مش قادر أفتح صور الجهاز' : 'Could not open the pictures',
        ),
      ),
    );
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
          ? Image(
              image: avatarImage(photo)!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _person(size),
            )
          : _person(size),
    );
  }

  Widget _person(double size) {
    final n = (name ?? '').trim();
    if (n.isNotEmpty) {
      return Center(
        child: Text(
          n.substring(0, 1).toUpperCase(),
          style: TextStyle(
            fontSize: size * 0.4,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF9A9A9F),
          ),
        ),
      );
    }
    return Icon(
      Icons.person,
      size: size * 0.62,
      color: const Color(0xFF9A9A9F),
    );
  }
}
