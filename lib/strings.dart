/// Arabic / English strings for the app chrome.
class S {
  final bool ar;
  const S(this.ar);

  String get appName => 'M. Shaban';
  String get appSub => ar ? 'أدوات هندسية' : 'Engineering Tools';

  // Hero
  String get heroTitle =>
      ar ? 'أدوات هندسية ذكية في متناول يدك' : 'Smart Engineering Tools at Your Fingertips';
  String get heroSub => ar ? 'احسب  •  صمّم  •  حلّل' : 'Calculate  •  Design  •  Analyze';
  String get explore => ar ? 'استكشف الأدوات' : 'Explore Tools';

  // Sections
  String get engineeringTools => ar ? 'الأدوات الهندسية' : 'Engineering Tools';
  String get viewAll => ar ? 'عرض الكل' : 'View All';
  String get recentlyUsed => ar ? 'الاستخدام الأخير' : 'Recently Used';
  String get recentEmpty =>
      ar ? 'ابدأ بالمحوّل وهتلاقي أدواتك هنا' : 'Start with the converter, your tools show here';
  String get soon => ar ? 'قريباً' : 'Soon';
  String get comingSoonTitle => ar ? 'الأداة دي جاية قريب' : 'This tool is coming soon';
  String get comingSoonBody => ar
      ? 'الشكل جاهز، والبرمجة هتتم في تحديث جاي.'
      : 'The shape is ready; the tool itself arrives in a later update.';
  String get open => ar ? 'فتح' : 'Open';

  // Bottom bar
  String get navHome => ar ? 'الرئيسية' : 'Home';
  String get navTools => ar ? 'الأدوات' : 'Tools';
  String get navFavorites => ar ? 'المفضلة' : 'Favorites';
  String get navSettings => ar ? 'الإعدادات' : 'Settings';
  String get favoritesEmpty => ar ? 'لسه مفيش أدوات في المفضلة' : 'No favorites yet';
  String get favoritesHint =>
      ar ? 'اضغط النجمة جنب أي أداة عشان تظهر هنا.' : 'Tap the star next to a tool to pin it here.';
  String get allTools => ar ? 'كل الأدوات' : 'All tools';

  // Settings
  String get settings => ar ? 'الإعدادات' : 'Settings';
  String get security => ar ? 'الأمان' : 'Security';
  String get general => ar ? 'اللغة والمظهر' : 'Language & appearance';
  String get aboutGroup => ar ? 'معلومات' : 'Information';
  String get fingerprint => ar ? 'قفل التطبيق ببصمة الإصبع' : 'Fingerprint app lock';
  String get backupPasscode => ar ? 'الرقم السري الاحتياطي' : 'Backup passcode';
  String get language => ar ? 'اللغة' : 'Language';
  String get darkMode => ar ? 'الوضع الليلي' : 'Dark mode';
  String get aboutApp => ar ? 'عن التطبيق' : 'About';
  String get version => ar ? 'الإصدار 1.0.0' : 'Version 1.0.0';
  String get soonToast => ar ? 'هيتفعّل في تحديث جاي' : 'Arrives in a later update';
  String get languageArabic => ar ? 'العربية' : 'Arabic';
  String get languageEnglish => ar ? 'English' : 'English';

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
  String get unitsCount => ar ? 'وحدة' : 'units';
  String get designedBy => 'Designed by M. Shaban';
}
