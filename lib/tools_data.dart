import 'package:flutter/material.dart';

import 'theme.dart';

/// One entry inside a card's sheet (a tool that belongs to that category).
class SubTool {
  final String en;
  final String ar;
  final bool ready;

  /// Which tool this row opens when [ready] is true.
  final String? id;

  /// The tool's own logo, shown on its card in the section screen.
  final String icon;

  const SubTool({
    required this.en,
    required this.ar,
    this.ready = false,
    this.id,
    this.icon = '',
  });

  String name(bool arabic) => arabic ? ar : en;
}

/// A section card on the home grid.
class ToolInfo {
  final String id;
  final String en;
  final String ar;
  final String subEn;
  final String subAr;

  /// Bundled picture, drawn edge to edge inside the card window.
  final String photo;
  final IconData icon;
  final Color color;

  /// True when tapping the card opens a working tool directly.
  final bool ready;

  /// True when the card opens its own section screen (even before the tools
  /// inside it exist).
  final bool section;

  /// Tools listed inside the card's sheet. Empty = nothing inside yet.
  final List<SubTool> sub;

  /// The one line the bell shows the first time this section is on a device.
  /// A section with a line here announces itself; null stays quiet.
  final String? noticeBody;

  const ToolInfo({
    required this.id,
    required this.en,
    required this.ar,
    required this.subEn,
    required this.subAr,
    required this.photo,
    required this.icon,
    required this.color,
    this.ready = false,
    this.section = false,
    this.sub = const [],
    this.noticeBody,
  });

  String name(bool arabic) => arabic ? ar : en;
  String subtitle(bool arabic) => arabic ? subAr : subEn;

  /// True when there is nothing to open inside the card yet.
  bool get isEmpty => !ready && sub.isEmpty;
}

/// The six sections, in the order he approved: HVAC, Fire Protection,
/// Plumbing, Unit Conversions, Utilities, Medical Gas.
const List<ToolInfo> kCards = [
  ToolInfo(
    id: 'hvac',
    en: 'HVAC',
    ar: 'حسابات HVAC',
    subEn: 'HVAC Calculations',
    subAr: 'أحمال ودكت وأنظمة هواء',
    photo: 'assets/sections/hvac.jpg',
    icon: Icons.ac_unit_rounded,
    color: kBlue,
    section: true,
    sub: [
      SubTool(
        en: 'ESP Calculator',
        ar: 'حاسبة الضغط الإستاتيكي',
        ready: true,
        id: 'esp-pwa',
        icon: 'assets/icon_esp.png',
      ),
      SubTool(
        en: 'HAP Loads Data Entry',
        ar: 'إدخال بيانات أحمال HAP',
        ready: true,
        id: 'hap-loads',
        icon: 'assets/icon_hap.png',
      ),
      SubTool(
        en: 'Cooling Loads R. of Thumb',
        ar: 'أحمال التبريد الاسترشادية',
        ready: true,
        id: 'cooling-loads',
        icon: 'assets/icon_cooling.png',
      ),
    ],
  ),
  ToolInfo(
    id: 'fire',
    en: 'Fire Protection',
    ar: 'مكافحة الحريق',
    subEn: 'Fire Protection',
    subAr: 'رشاشات ومضخات',
    photo: 'assets/sections/fire.jpg',
    icon: Icons.local_fire_department_rounded,
    color: kRed,
    section: true,
    sub: [
      SubTool(
        en: 'Sprinkler Pipe Size',
        ar: 'أقطار مواسير الرشاشات',
        ready: true,
        id: 'sprinkler',
        icon: 'assets/icon_sprinkler.png',
      ),
    ],
  ),
  ToolInfo(
    id: 'plumbing',
    en: 'Plumbing',
    ar: 'السباكة',
    subEn: 'Plumbing',
    subAr: 'مواسير ووصلات وأنظمة',
    photo: 'assets/sections/plumbing.jpg',
    icon: Icons.water_drop_rounded,
    color: Color(0xFF0A84FF),
    section: true,
  ),
  ToolInfo(
    id: 'units',
    en: 'Unit Conversions',
    ar: 'تحويل الوحدات',
    subEn: 'Unit Conversions',
    subAr: 'تحويل بين كل الوحدات',
    photo: 'assets/sections/units.jpg',
    icon: Icons.swap_horiz_rounded,
    color: kGreen,
    ready: true,
  ),
  ToolInfo(
    id: 'utilities',
    en: 'Utilities',
    ar: 'أدوات إضافية',
    subEn: 'Utilities',
    subAr: 'أدوات هندسية مفيدة',
    photo: 'assets/sections/utilities.jpg',
    icon: Icons.handyman_rounded,
    color: kAmber,
    section: true,
    sub: [
      SubTool(
        en: 'Free AI Websites',
        ar: 'مواقع الذكاء الاصطناعي المجانية',
        ready: true,
        id: 'ai',
        icon: 'assets/icon_ai.png',
      ),
    ],
  ),
  ToolInfo(
    id: 'medgas',
    en: 'Medical Gas',
    ar: 'الغازات الطبية',
    subEn: 'Medical Gas',
    subAr: 'شبكات الغازات الطبية',
    photo: 'assets/sections/medgas.jpg',
    icon: Icons.local_hospital_rounded,
    color: Color(0xFF2FB37A),
    section: true,
  ),
  ToolInfo(
    id: 'interview',
    en: 'Interview Questions',
    ar: 'أسئلة إنترفيو',
    subEn: 'Interview Questions',
    subAr: 'أسئلة وأجوبة للمهندسين حديثي التخرج',
    photo: 'assets/photos/tools.jpg',
    icon: Icons.question_answer_rounded,
    color: Color(0xFF5856D6),
    ready: true,
    noticeBody: '40 سؤال في 4 تصنيفات (ميكانيكا عامة، HVAC، حريق، سباكة) — '
        'كل سؤال بزرار «إجابة» يفتح الجواب ويقفله.',
  ),
];

/// The quick chips under the search field: his four web tools, one tap away.
class QuickTool {
  final String id;
  final String label;
  final String icon;

  const QuickTool(this.id, this.label, this.icon);
}

const List<QuickTool> kQuickTools = [
  QuickTool('esp-pwa', 'ESP', 'assets/icon_esp.png'),
  QuickTool('hap-loads', 'HAP', 'assets/icon_hap.png'),
  QuickTool('cooling-loads', 'Cooling', 'assets/icon_cooling.png'),
  QuickTool('sprinkler', 'Sprinkler', 'assets/icon_sprinkler.png'),
];
