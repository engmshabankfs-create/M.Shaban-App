/// Every word the installer says, in the two languages it speaks.
///
/// One class, so a sentence cannot exist in Arabic and be forgotten in
/// English: the window was approved in both, and it is the same window in
/// both. The Arabic is the design's own copy, kept as it was written.
class InstallerCopy {
  const InstallerCopy(this.ar);

  final bool ar;

  /// "M.Shaban" inside an Arabic sentence has to keep its own direction, or
  /// the words around it slide over each other and the full stop jumps to the
  /// wrong end of the name.
  static const String _brand = '\u2066M.Shaban\u2069';

  /// The same name on a button, where nothing follows it: the isolate there
  /// swallowed the spaces around it and the three words ran together, so this
  /// one leans on the spaces the sentence already has.
  static const String _brandPlain = 'M.Shaban';

  String get appName => 'M.Shaban';
  String get appSubtitle =>
      ar ? 'أدوات الهندسة الميكانيكية' : 'Mechanical engineering tools';

  // The line above the icon: one word about where the install stands.
  String get eyebrowInstalling => ar ? 'جارٍ التجهيز' : 'Setting up';
  String get eyebrowCompleted => ar ? 'اكتمل التثبيت' : 'All done';
  String get eyebrowFailed => ar ? 'توقف التثبيت' : 'Installation stopped';

  // The one sentence each state says in its largest type.
  String get titleInstalling =>
      ar ? 'جاري تثبيت $_brand' : 'Installing $_brand';
  String get titleCompleted => ar ? 'كل شيء جاهز' : 'You\u2019re all set';
  String get titleFailed => ar ? 'حدث خطأ' : 'Something went wrong';

  // What the sentence under the title says.
  String get statusInstalling => ar
      ? 'جاري تثبيت التطبيق \u2014 يُرجى إبقاء هذه النافذة مفتوحة.'
      : 'Installing the app \u2014 please keep this window open.';
  String get statusCompleted => ar
      ? 'أصبح $_brand جاهزًا للاستخدام. وسيُفتح تلقائيًا خلال لحظات.'
      : '$_brand is ready to use. It will reopen on its own in a moment.';
  String get statusFailed => ar
      ? 'تعذّر تثبيت $_brand. تحقق من الاتصال ثم حاول مرة أخرى.'
      : '$_brand couldn\u2019t be installed. Check your connection, then try '
          'again.';

  /// The line under the progress bar while files are being written. The
  /// install reports its own step when it has one; this is the design's.
  String get stepCopying =>
      ar ? 'جارٍ نسخ ملفات التطبيق…' : 'Copying application files…';

  String get openNow =>
      ar ? 'فتح $_brandPlain الآن' : 'Open $_brandPlain now';
  String get openingAutomatically =>
      ar ? 'جارٍ الفتح تلقائيًا…' : 'Opening automatically…';
  String get close => ar ? 'إغلاق' : 'Close';
  String get tryAgain => ar ? 'حاول مرة أخرى' : 'Try again';

  String get footer => ar
      ? 'أدوات حسابية للمهندسين الميكانيكيين'
      : 'Engineering tools for mechanical engineers';
  String get pill => ar ? 'المثبّت' : 'INSTALLER';

  // The window's own buttons, for the tooltips Windows users expect.
  String get minimizeLabel => ar ? 'تصغير' : 'Minimize';
  String get maximizeLabel => ar ? 'تكبير' : 'Maximize';
  String get closeLabel => ar ? 'إغلاق' : 'Close';
}
