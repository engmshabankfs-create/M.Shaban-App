/// Arabic / English strings for the app chrome.
class S {
  final bool ar;
  const S(this.ar);

  String get appTitle => ar ? 'أدوات م. شعبان' : 'M.Shaban Tools';
  String get tagline => ar
      ? 'كل أدواتك الهندسية في مكان واحد'
      : 'All your engineering tools in one place';
  String get soon => ar ? 'قريباً' : 'Soon';
  String get soonBody => ar
      ? 'الأداة دي هتشتغل جوه التطبيق في تحديث جاي.'
      : 'This tool is coming inside the app in a later update.';
  String get open => ar ? 'فتح' : 'Open';
  String get designedBy => 'Designed by M. Shaban';

  // Converter
  String get converterTitle => ar ? 'محوّل الوحدات العملاق' : 'Giant Unit Converter';
  String get from => ar ? 'من' : 'From';
  String get to => ar ? 'إلى' : 'To';
  String get value => ar ? 'القيمة' : 'Value';
  String get swap => ar ? 'تبديل' : 'Swap';
  String get allUnits => ar ? 'كل الوحدات' : 'All units';
  String get categories => ar ? 'الفئات' : 'Categories';
  String get searchCategory => ar ? 'ابحث عن فئة…' : 'Search a category…';
  String get searchUnit => ar ? 'ابحث عن وحدة…' : 'Search a unit…';
  String get enterValue => ar ? 'أدخل القيمة' : 'Enter a value';
  String get invalid => ar ? 'قيمة غير صحيحة' : 'Invalid value';
  String get back => ar ? 'رجوع' : 'Back';
  String get unit => ar ? 'الوحدة' : 'Unit';
  String get result => ar ? 'النتيجة' : 'Result';
  String get categoriesCount => ar ? 'فئة' : 'categories';
  String get unitsCount => ar ? 'وحدة' : 'units';
  String get toolsCount => ar ? '٦ أدوات' : '6 tools';

  String get langButton => ar ? 'EN' : 'ع';
  String get themeLight => ar ? 'الوضع الفاتح' : 'Light mode';
  String get themeDark => ar ? 'الوضع الغامق' : 'Dark mode';
}
