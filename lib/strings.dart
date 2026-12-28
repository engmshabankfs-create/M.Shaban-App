/// Arabic / English strings for the app chrome.
class S {
  final bool ar;
  const S(this.ar);

  String get appName => 'M. Shaban';
  String get appSub => ar ? 'أدوات هندسية' : 'Engineering Tools';

  // Hero
  String get heroTitle => ar
      ? 'أدوات هندسية ذكية في متناول يدك'
      : 'Smart Engineering Tools at Your Fingertips';
  String get heroSub =>
      ar ? 'احسب  •  صمّم  •  حلّل' : 'Calculate  •  Design  •  Analyze';
  String get explore => ar ? 'استكشف الأدوات' : 'Explore Tools';

  // Home
  String get searchHint => ar ? 'ابحث عن أداة' : 'Search for a tool';
  String get sections => ar ? 'الأقسام' : 'Sections';
  String get noResults =>
      ar ? 'لا توجد نتائج بهذا الاسم' : 'Nothing matches that name';

  // Notifications
  String get notifications => ar ? 'الإشعارات' : 'Notifications';
  String get noNotifications =>
      ar ? 'لا توجد إشعارات بعد' : 'No notifications yet';
  String get noNotificationsBody => ar
      ? 'أي جديد يوصل من الأدوات هيظهر هنا.'
      : 'Anything new from your tools shows up here.';

  /// The one control on the bell that takes something away.
  String get deleteAll => ar ? 'حذف جميع الرسائل' : 'Delete all messages';
  String get deleteAllBody => ar
      ? 'هتتمسح كل الرسائل من الجرس، ومش هينفع ترجعها.'
      : 'Every message in the bell is deleted, and it cannot be brought back.';

  // Push: the state of this device's own token, shown so a student who never
  // gets a message can see why without asking.
  String get pushOk => ar
      ? 'الإشعارات مسجّلة على الجهاز ده'
      : 'Notifications are registered on this device';
  String get pushOkBody => ar
      ? 'هتوصلك رسائل الأدوات على التليفون ده.'
      : 'Tool messages reach this phone.';
  String get pushOff => ar
      ? 'الإشعارات مش مسجّلة على الجهاز ده'
      : 'Notifications are not registered on this device';
  String get pushOffBody => ar
      ? 'مش هتوصلك رسائل لحد ما تتسجل. جرّب تاني.'
      : 'No message reaches this phone until it is registered. Try again.';
  String get pushSignedOut => ar ? 'مش مسجّل دخول' : 'Signed out';
  String get pushSignedOutBody => ar
      ? 'الإشعارات بتبدأ بعد ما تسجّل دخول.'
      : 'Notifications start after you sign in.';
  String get pushRetry => ar ? 'إعادة المحاولة' : 'Try again';
  String get pushBusy => ar ? 'بيتسجل…' : 'Registering…';

  // Sections
  String get engineeringTools => ar ? 'الأدوات الهندسية' : 'Engineering Tools';
  String get viewAll => ar ? 'عرض الكل' : 'View All';
  String get recentlyUsed => ar ? 'الاستخدام الأخير' : 'Recently Used';
  String get recentEmpty => ar
      ? 'ابدأ بالمحوّل وستجد أدواتك هنا'
      : 'Start with the converter, your tools show here';
  String get soon => ar ? 'قريباً' : 'Soon';
  String get comingSoonTitle =>
      ar ? 'هذه الأداة ستتوفر قريبًا' : 'This tool is coming soon';
  String get comingSoonBody => ar
      ? 'الشكل جاهز، وستكتمل البرمجة في تحديث قادم.'
      : 'The shape is ready; the tool itself arrives in a later update.';
  String get open => ar ? 'فتح' : 'Open';
  String get sectionSoonBody => ar
      ? 'ستُضاف أدوات هذا القسم في تحديث قادم.'
      : 'The tools in this section arrive in a later update.';

  // Bottom bar
  String get navHome => ar ? 'الرئيسية' : 'Home';
  String get navTools => ar ? 'الأدوات' : 'Tools';
  String get navFavorites => ar ? 'المفضلة' : 'Favorites';
  String get navSettings => ar ? 'الإعدادات' : 'Settings';
  String get navSubscriptions => ar ? 'الاشتراكات' : 'Subscriptions';
  String get favoritesEmpty =>
      ar ? 'لا توجد أدوات في المفضلة بعد' : 'No favorites yet';
  String get favoritesHint => ar
      ? 'اضغط النجمة بجوار أي أداة لتظهر هنا.'
      : 'Tap the star next to a tool to pin it here.';
  String get allTools => ar ? 'كل الأدوات' : 'All tools';

  // Settings
  String get settings => ar ? 'الإعدادات' : 'Settings';
  String get security => ar ? 'الأمان' : 'Security';
  String get general => ar ? 'اللغة والمظهر' : 'Language & appearance';

  /// The group that now holds language and appearance as two separate rows.
  String get generalGroup => ar ? 'العام' : 'General';
  String get aboutGroup => ar ? 'معلومات' : 'Information';
  String get fingerprint =>
      ar ? 'قفل التطبيق ببصمة الإصبع' : 'Fingerprint app lock';
  String get backupPasscode => ar ? 'الرقم السري الاحتياطي' : 'Backup passcode';
  String get language => ar ? 'اللغة' : 'Language';

  String get appearance => ar ? 'المظهر' : 'Appearance';
  String get darkMode => ar ? 'الوضع الليلي' : 'Dark mode';
  String get aboutApp => ar ? 'عن التطبيق' : 'About';
  String get version => ar ? 'الإصدار 1.1.0' : 'Version 1.1.0';
  String get soonToast =>
      ar ? 'هيتفعّل في تحديث جاي' : 'Arrives in a later update';
  String get languageArabic => ar ? 'العربية' : 'Arabic';
  String get languageEnglish => ar ? 'English' : 'English';

  // Section screen
  String get chooseTool => ar ? 'اختر الأداة' : 'Choose the tool';

  // Interview questions
  String get interview => ar ? 'أسئلة إنترفيو' : 'Interview Questions';
  String get interviewSub => ar
      ? 'أسئلة وأجوبة للمهندسين حديثي التخرج'
      : 'Questions and answers for fresh engineers';
  String get iqSearch => ar ? 'ابحث في الأسئلة' : 'Search the questions';
  String get iqAnswer => ar ? 'إجابة' : 'Answer';
  String get iqHide => ar ? 'إخفاء' : 'Hide';
  String iqCount(int n) =>
      ar ? '$n سؤال' : (n == 1 ? '1 question' : '$n questions');
  String get iqEmpty =>
      ar ? 'ستُضاف الأسئلة قريبًا' : 'The questions arrive soon';
  String get iqEmptyBody => ar
      ? 'المحتوى بيتجهز، وهيظهر هنا أول ما يوصل.'
      : 'The content is being prepared and appears here once it lands.';
  String get iqNoMatch =>
      ar ? 'لا يوجد سؤال بهذه الكلمة' : 'No question matches that';

  // Converter
  String get converterTitle =>
      ar ? 'محوّل الوحدات العملاق' : 'Giant Unit Converter';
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
  String get categoryLabel => ar ? 'الفئة' : 'Category';
  String get allCategories => ar ? 'كل الفئات' : 'All categories';
  String remainingUnitsTitle(String name) =>
      ar ? 'باقي وحدات $name' : 'Remaining $name units';
  String remainingUnitsHint(int count) => ar
      ? '$count وحدة تانية · تفتحها لما تحتاجها'
      : '$count more units · open them when you need them';
  String get designedBy => 'Designed by M. Shaban';

  // Files and printing from inside a tool
  String get fileSaving => ar ? 'بيتحمّل…' : 'Preparing the file…';
  String get fileSaved => ar
      ? 'الملف جاهز — اختر مكان الحفظ أو اطبع'
      : 'File ready — choose where to save or print it';
  String get fileFailed => ar ? 'تعذّر حفظ الملف' : 'Could not save the file';

  /// The share sheet closed without saving: never a success.
  String get fileNotSaved =>
      ar ? 'مفيش حفظ — العملية اتلغت' : 'Nothing was saved - it was cancelled';

  /// The file was written but nothing on the device can take it.
  String get fileNoApp => ar
      ? 'مفيش تطبيق على الجهاز بياخد الملف ده'
      : 'No app on this device can take this file';

  /// Windows: Downloads refused, the file went to the temporary folder instead.
  String get fileNotInDownloads => ar
      ? 'مقدرتش أحفظ في Downloads. الملف اتحفظ مؤقتًا هنا:'
      : 'Could not save to Downloads. The file was kept here for now:';

  /// The sheet opened and the platform cannot say what came of it: neither a
  /// success nor a failure, and it must not read as either.
  String get fileShareUnknown => ar
      ? 'اتفتح تطبيق المشاركة، والجهاز مش بيقول الملف اتحفظ ولا لأ'
      : 'The share sheet opened; this device cannot confirm the save';
  String get fileDiskFailed => ar
      ? 'مش قادر أكتب الملف على الجهاز — المساحة أو الصلاحيات'
      : 'Could not write the file to this device - space or permissions';
  String get fileNetworkFailed => ar
      ? 'مش قادر أنزّل الملف — النت قطع'
      : 'Could not download the file - the connection dropped';
  String fileServerFailed(int status) => ar
      ? 'السيرفر رفض التحميل (كود $status)'
      : 'The server refused the download ($status)';
  String get fileTooBig => ar
      ? 'الملف أكبر من الحد المسموح، مش هينزل'
      : 'The file is larger than this app will save';
  String get printFailed =>
      ar ? 'تعذّر فتح الطباعة' : 'Could not open printing';

  /// The app's print call never answered: the page prints by itself instead,
  /// and he is told why nothing appeared.
  String get printTimeout => ar
      ? 'الطباعة ماخدتش رد من النظام — جرّب تاني'
      : 'Printing got no answer from the system - try again';

  /// Windows: the Save As window's own title.
  String get saveDialogTitle => ar ? 'احفظ الملف' : 'Save the file';

  /// Where the file went when he chose the place himself.
  String get fileSavedTo => ar ? 'اتحفظ الملف في' : 'The file was saved to';

  // Lock
  String get appLocked => ar ? 'التطبيق مقفول' : 'App locked';
  String get appLockedHint => ar
      ? 'افتح ببصمة الإصبع أو بالرقم السري'
      : 'Unlock with your fingerprint or passcode';
  String get unlockFingerprint =>
      ar ? 'افتح ببصمة الإصبع' : 'Unlock with fingerprint';
  String get usePasscode => ar ? 'استخدم الرقم السري' : 'Use passcode';
  String get passcodeHint => ar ? '٤ إلى ٦ أرقام' : '4 to 6 digits';
  String get cancel => ar ? 'إلغاء' : 'Cancel';

  /// The only button on the About window: it closes, it is not a promise.
  String get close => ar ? 'إغلاق' : 'Close';
  String get confirm => ar ? 'تأكيد' : 'Confirm';

  /// A tool page that did not open. The sentence the tool screen shows under
  /// its own icon, in the language the app is running in.
  String get pageNotOpening =>
      ar ? 'الصفحة لا تُفتح' : 'The page is not opening';

  /// The same, with the deadline it waited: the retry and the first load share
  /// it, so a stuck page always ends in this line and not in a spinner.
  String pageNotOpeningAfter(String seconds) => ar
      ? 'الصفحة لا تُفتح خلال $seconds ثانية'
      : 'The page did not open within $seconds seconds';

  /// Why a Windows tool page cannot open at all: WebView2 is what draws it.
  String get webviewMissing => ar
      ? 'إذا لم يكن WebView2 مثبّتًا فلن يعرض التطبيق الصفحة.'
      : 'If WebView2 is not installed the app cannot show the page.';
  String get setPasscodeTitle =>
      ar ? 'عيّن رقم سري احتياطي' : 'Set a backup passcode';
  String get confirmPasscodeTitle =>
      ar ? 'أكد الرقم السري' : 'Confirm the passcode';
  String get enterPasscodeTitle =>
      ar ? 'اكتب الرقم السري' : 'Enter the passcode';
  String get passcodeMismatch =>
      ar ? 'الرقمان غير متطابقين' : 'The two passcodes do not match';
  String get wrongPasscode => ar ? 'الرقم السري غلط' : 'Wrong passcode';
  String get passcodeNotSet => ar ? 'لم يتم التعيين' : 'Not set';
  String get noBiometricsTitle => ar
      ? 'لا توجد بصمة مسجّلة على الجهاز'
      : 'No fingerprint set up on this device';
  String get noBiometricsBody => ar
      ? 'التطبيق هيتقفل بالرقم السري بس. تقدر تسجل بصمة من إعدادات الجهاز وتفعّلها بعدين.'
      : 'The app will lock with the passcode only. You can add a fingerprint in the phone settings later.';
  String get lockOnToast => ar ? 'القفل اتفعّل' : 'Lock is on';
  String get lockOffToast => ar ? 'القفل اتقفل' : 'Lock is off';
}
