import 'package:flutter/material.dart';

import 'theme.dart';

/// One entry inside a card's sheet (a tool that belongs to that category).
class SubTool {
  final String en;
  final String ar;
  final bool ready;

  /// Which tool this row opens when [ready] is true.
  final String? id;

  const SubTool({
    required this.en,
    required this.ar,
    this.ready = false,
    this.id,
  });

  String name(bool arabic) => arabic ? ar : en;
}

/// A card on the home grid.
class ToolInfo {
  final String id;
  final String en;
  final String ar;
  final String subEn;
  final String subAr;
  final String photo;
  final IconData icon;
  final Color color;

  /// True when tapping the card opens a working tool directly.
  final bool ready;

  /// Tools listed inside the card's sheet. Empty = pure placeholder card.
  final List<SubTool> sub;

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
    this.sub = const [],
  });

  String name(bool arabic) => arabic ? ar : en;
  String subtitle(bool arabic) => arabic ? subAr : subEn;
}

const List<ToolInfo> kCards = [
  ToolInfo(
    id: 'hvac',
    en: 'HVAC Tools',
    ar: 'أدوات التكييف',
    subEn: 'Loads, Ducts, Air Systems',
    subAr: 'أحمال، دكت، أنظمة هواء',
    photo: 'assets/photos/hvac.jpg',
    icon: Icons.ac_unit_rounded,
    color: kBlue,
    sub: [
      SubTool(
        en: 'ESP Calculator',
        ar: 'حاسبة الضغط الإستاتيكي',
        ready: true,
        id: 'esp-pwa',
      ),
      SubTool(
        en: 'HAP Loads Data Entry',
        ar: 'إدخال بيانات أحمال HAP',
        ready: true,
        id: 'hap-loads',
      ),
      SubTool(
        en: 'Cooling Loads R. of Thumb',
        ar: 'أحمال التبريد الاسترشادية',
        ready: true,
        id: 'cooling-loads',
      ),
    ],
  ),
  ToolInfo(
    id: 'fire',
    en: 'Fire Fighting Tools',
    ar: 'أدوات مكافحة الحريق',
    subEn: 'Sprinklers, Pumps, Safety',
    subAr: 'رشاشات، مضخات، سلامة',
    photo: 'assets/photos/fire.jpg',
    icon: Icons.local_fire_department_rounded,
    color: kRed,
    sub: [
      SubTool(
        en: 'Sprinkler Pipe Size',
        ar: 'أقطار مواسير الرشاشات',
        ready: true,
        id: 'sprinkler',
      ),
    ],
  ),
  ToolInfo(
    id: 'plumbing',
    en: 'Plumbing Tools',
    ar: 'أدوات السباكة',
    subEn: 'Pipes, Fittings, Systems',
    subAr: 'مواسير، وصلات، أنظمة',
    photo: 'assets/photos/plumbing.jpg',
    icon: Icons.water_drop_rounded,
    color: Color(0xFF0A84FF),
  ),
  ToolInfo(
    id: 'calc',
    en: 'Engineering Calculators',
    ar: 'الآلات الحاسبة الهندسية',
    subEn: 'Quick & Accurate Calculations',
    subAr: 'حسابات سريعة ودقيقة',
    photo: 'assets/photos/calc.jpg',
    icon: Icons.calculate_rounded,
    color: Color(0xFF5856D6),
    sub: [
      SubTool(
        en: 'Giant Unit Converter',
        ar: 'محوّل الوحدات العملاق',
        ready: true,
        id: 'units',
      ),
    ],
  ),
  ToolInfo(
    id: 'units',
    en: 'Unit Converter',
    ar: 'محوّل الوحدات',
    subEn: 'Convert Between Units',
    subAr: 'تحويل بين كل الوحدات',
    photo: 'assets/photos/units.jpg',
    icon: Icons.swap_horiz_rounded,
    color: kGreen,
    ready: true,
  ),
  ToolInfo(
    id: 'more',
    en: 'More Utilities',
    ar: 'أدوات إضافية',
    subEn: 'Useful Engineering Tools',
    subAr: 'أدوات هندسية مفيدة',
    photo: 'assets/photos/tools.jpg',
    icon: Icons.handyman_rounded,
    color: kAmber,
    sub: [
      SubTool(
        en: 'Free AI Websites',
        ar: 'مواقع الذكاء الاصطناعي المجانية',
        ready: true,
        id: 'ai',
      ),
    ],
  ),
  ToolInfo(
    id: 'pump',
    en: 'Fire Pump',
    ar: 'مضخات الحريق',
    subEn: 'Pump Calculations',
    subAr: 'حسابات المضخات',
    photo: 'assets/photos/pump.jpg',
    icon: Icons.water_rounded,
    color: kRed,
  ),
  ToolInfo(
    id: 'ductsize',
    en: 'Duct Size',
    ar: 'مقاسات الدكت',
    subEn: 'Sizing & Air Velocity',
    subAr: 'المقاسات وسرعة الهواء',
    photo: 'assets/photos/ductsize.jpg',
    icon: Icons.air_rounded,
    color: Color(0xFF30B0C7),
  ),
];
