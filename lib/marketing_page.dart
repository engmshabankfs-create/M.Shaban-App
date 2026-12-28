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
            ? 'كل درس بيتشفر ويقفل بمفتاح الباكدج بتاعك، وبيتفرج عليه من جوه التطبيق بس. مفيش نسخة تتنزّل، ومفيش حد يقدر يسرق الكورس.'
            : 'Every lesson is encrypted and sealed with your package key, and plays inside the app only. There is no copy to download and no way to lift the course.',
      ),
      _Point(
        Icons.play_circle_outline_rounded,
        const Color(0xFF30B0C7),
        ar ? 'كورسك في مكان واحد' : 'Your course in one place',
        ar
            ? 'الطلبة بيلاقوا الباقات والدروس مرتّبة، بصور وأسماء وعدد دروس، وبيفتحوا اللي مسموح لهم بيه بس.'
            : 'Students find the packages and lessons laid out, with covers, names and lesson counts, and open only what they are allowed to.',
      ),
      _Point(
        Icons.dashboard_customize_rounded,
        const Color(0xFF5856D6),
        ar ? 'نسخة أدمن ليك' : 'An admin build for you',
        ar
            ? 'بتدير منها الطلبة والباقات والدروس، وتحدد مدة الاشتراك وتاريخه، والأجهزة المسموحة لكل طالب، وتبعت إشعارات، وتشوف سجل بكل حركة، وفي سلة محذوفين ترجّع منها بالغلط.'
            : 'Manage students, packages and courses, set the term and its dates and how many devices each student may use, send notifications, read a log of every change, and restore from the deleted bin.',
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
          ar ? 'سوّق كورسك' : 'Market your course',
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: c.text),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          _hero(c),
          const SizedBox(height: 18),
          for (final p in points) ...[
            _point(c, p),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          _videoSlot(c),
          const SizedBox(height: 18),
          _terms(c),
          const SizedBox(height: 18),
          _contact(c, context),
        ],
      ),
    );
  }

  Widget _hero(AppColors c) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF0B2545), Color(0xFF14498F)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ar ? 'حط كورسك على المنصة' : 'Put your course on the platform',
            style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            ar
                ? 'فيديوهاتك محمية، طلبتك بيلاقوا كورسك منظّم، والتحكم كله في إيدك من نسخة أدمن خاصة بيك.'
                : 'Your videos stay protected, your students find your course organised, and the controls are all yours in an admin build of your own.',
            style: TextStyle(
                fontSize: 13,
                height: 1.7,
                color: Colors.white.withValues(alpha: 0.86)),
          ),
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
              child: Icon(Icons.play_arrow_rounded, size: 26, color: c.secondary),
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
                ? 'تفاصيل الاشتراك والشروط بتتفق عليها مع الإدارة على طول — الصفحة دي للتعريف بالمنصة بس.'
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
          ar ? 'كلّم الإدارة' : 'Talk to the admin',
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
