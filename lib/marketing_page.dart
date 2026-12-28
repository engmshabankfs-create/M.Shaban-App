import 'package:flutter/material.dart';

import 'support.dart';
import 'theme.dart';

/// «سوّق كورسك»: the page for a course owner who wants to put his course on
/// the platform and sell it to his own students.
///
/// It says what the platform does - the videos are encrypted and cannot be
/// downloaded, the course is shown to students in one organised place, and the
/// owner gets the admin build with the controls we actually built - and it
/// leaves every number out: prices and terms are the admin's to agree, so the
/// page ends on the one way to reach him.
class MarketingPage extends StatelessWidget {
  const MarketingPage({super.key, this.ar = true});

  final bool ar;

  @override
  Widget build(BuildContext context) {
    final c = AppColors(Theme.of(context).brightness == Brightness.dark);
    final points = <_Point>[
      _Point(
        Icons.lock_rounded,
        const Color(0xFF0A84FF),
        ar ? 'فيديوهاتك محمية' : 'Your videos are protected',
        ar
            ? 'دروسك تُشاهد من داخل التطبيق فقط، ولا توجد نسخة قابلة للتنزيل ولا ملف يخرج منه. وأثناء تشغيل الدرس لا يمكن تصوير الشاشة أو تسجيلها على الموبايل والكمبيوتر.'
            : 'Your lessons play inside the app only: there is no copy to download and no file that leaves it. While a lesson plays, the screen cannot be captured or recorded on Android or on Windows.',
      ),
      _Point(
        Icons.play_circle_outline_rounded,
        const Color(0xFF30B0C7),
        ar ? 'كورسك في مكان واحد' : 'Your course in one place',
        ar
            ? 'يجد الطلبة الباقات والدروس مرتبة، بالصور والأسماء وعدد الدروس، ولا يفتحون إلا ما سُمح لهم به.'
            : 'Students find the packages and lessons laid out, with covers, names and lesson counts, and open only what they are allowed to.',
      ),
      _Point(
        Icons.verified_user_rounded,
        const Color(0xFF34C759),
        ar ? 'التحكم في يدك' : 'The controls stay yours',
        ar
            ? 'الموظفون الذين تضيفهم يرون المشتركين فقط، وكل حركة يقومون بها تُسجَّل بأسمائهم، ويمكنك تحديد عدد المشتركين لكل واحد منهم.'
            : 'The staff you add see subscribers only, every move they make is logged under their name, and you set how many subscribers each one may hold.',
      ),
      _Point(
        Icons.verified_user_rounded,
        const Color(0xFF34C759),
        ar ? 'التحكم في إيدك' : 'The controls stay yours',
        ar
            ? 'الموظفين اللي تضيفهم بيشوفوا المشتركين بس، وكل حركة بيعملوها بتتسجل باسمهم، وتقدر تحدد لكل واحد عدد مشتركين.'
            : 'The staff you add see subscribers only, every move they make is logged under their name, and you set how many subscribers each one may hold.',
      ),
    ];

    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.page,
        title: Text(
          ar ? 'احمي كورسك' : 'Protect your course',
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: c.text),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          for (final p in points.take(2)) ...[
            _point(c, p),
            const SizedBox(height: 10),
          ],
          // The admin build comes before the staff card: it is the whole of
          // what the owner gets, and the staff rules sit under it.
          _admin(c),
          const SizedBox(height: 10),
          _point(c, points[2]),
          const SizedBox(height: 10),
          _videoSlot(c),
          const SizedBox(height: 18),
          _terms(c),
          const SizedBox(height: 18),
          _contact(c, context),
        ],
      ),
    );
  }

  Widget _point(AppColors c, _Point p) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(p.icon, size: 20, color: p.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.title,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                      height: 1.4),
                ),
                const SizedBox(height: 4),
                Text(
                  p.body,
                  style: TextStyle(
                      fontSize: 12.5, height: 1.7, color: c.secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The admin build, written out: every one of these is a screen we built
  /// and he uses today, so the page can promise it without a footnote.
  Widget _admin(AppColors c) {
    final items = ar
        ? const <String>[
            'الطلبة: إضافة طالب، وإيقافه وإعادته، وتعديل بياناته وملاحظاته.',
            'الباقات والكورسات: إنشاء باقة وإضافة دروسها وترتيبها وتغيير صورها.',
            'التواريخ: تحديد بداية الاشتراك وآخره لكل طالب، والصفحة تحسب المتبقي.',
            'الأجهزة: تحديد عدد الأجهزة التي يفتح منها كل طالب، ومسح جهاز قديم عند تجاوز الحد.',
            'الموظفون: إضافة موظف بحد أقصى للمشتركين، وكل حركة تُسجَّل باسمه.',
            'الإشعارات: إرسال إشعار لطلبة معيّنين أو للجميع من الصفحة نفسها.',
            'السجل: كل حركة تمت على الحسابات، بمَن ومتى.',
            'سلة المحذوفين: استرجاع أي حساب حُذف بالخطأ دون إعادة بنائه.',
          ]
        : const <String>[
            'Students: add a student, suspend and restore them, edit their details and notes.',
            'Packages and courses: create a package, add its lessons, order them, change the covers.',
            'Dates: set the start and the end of each student term, and the page counts what is left.',
            'Devices: decide how many devices each student may open, and clear an old one when they run out.',
            'Staff: add a staff member with a cap on subscribers, and every move is logged under their name.',
            'Notifications: send to chosen students or to everyone from the same page.',
            'The log: every change made to an account, by whom and when.',
            'The deleted bin: a student removed by mistake comes back without being rebuilt.',
          ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF5856D6).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.dashboard_customize_rounded,
                    size: 20, color: Color(0xFF5856D6)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ar ? 'نسخة أدمن لك' : 'An admin build for you',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.text,
                      height: 1.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final line in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Color(0xFF5856D6),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      line,
                      style: TextStyle(
                          fontSize: 12.5, height: 1.7, color: c.secondary),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The slot the demo video will sit in. It is deliberately empty: nothing
  /// plays here until he records it, and an empty frame that says so is
  /// better than a video that is not his.
  Widget _videoSlot(AppColors c) {
    return Container(
      height: 176,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.separator),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: c.separator.withValues(alpha: 0.35),
                shape: BoxShape.circle,
              ),
              child:
                  Icon(Icons.play_arrow_rounded, size: 26, color: c.secondary),
            ),
            const SizedBox(height: 10),
            Text(
              ar ? 'فيديو شرح للمنصة' : 'A walkthrough of the platform',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: c.text),
            ),
            const SizedBox(height: 4),
            Text(
              ar ? 'قريبًا' : 'Coming soon',
              style: TextStyle(fontSize: 12, color: c.secondary),
            ),
          ],
        ),
      ),
    );
  }

  /// No price and no number anywhere: the terms are the admin's to agree, and
  /// the page says exactly that instead of leaving him to guess.
  Widget _terms(AppColors c) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 17, color: c.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            ar
                ? 'تفاصيل الاشتراك والشروط تُتَّفق عليها مع الإدارة مباشرة، وهذه الصفحة للتعريف بالمنصة فقط.'
                : 'Subscription terms are agreed with the admin directly. This page only describes the platform.',
            style: TextStyle(fontSize: 12, height: 1.7, color: c.secondary),
          ),
        ),
      ],
    );
  }

  Widget _contact(AppColors c, BuildContext context) {
    return SizedBox(
      height: 48,
      child: FilledButton.icon(
        onPressed: () => Support.open(context, ar: ar),
        style: FilledButton.styleFrom(
          backgroundColor: kBlue,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.chat_bubble_rounded,
            size: 18, color: Colors.white),
        label: Text(
          ar ? 'تواصل مع الإدارة' : 'Talk to the admin',
          style: const TextStyle(
              fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
        ),
      ),
    );
  }
}

class _Point {
  const _Point(this.icon, this.color, this.title, this.body);

  final IconData icon;
  final Color color;
  final String title;
  final String body;
}
