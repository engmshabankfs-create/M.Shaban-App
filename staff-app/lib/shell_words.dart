/// The words the app itself shows, beside the staff page: the update download,
/// the installer and the permission screens.
///
/// The page carries its own language switch, so the app asks the page which
/// language is on before it shows anything and answers in that one.
class ShellWords {
  const ShellWords(this.ar);

  final bool ar;

  String get updateTitle => ar ? 'تحديث نسخة الموظف' : 'Staff app update';

  /// The card Windows shows while the installer is being downloaded.
  String updateDownloading(String v) => ar
      ? 'بينزّل الإصدار $v. بعد ما ينزل هيفتح المثبّت، وهو اللي هيطلب إذن الجهاز ويثبّت ويفتح التطبيق تاني.'
      : 'Downloading version $v. When it is done the installer opens, asks Windows for permission, installs, and opens the app again.';

  /// The Windows shell could not open the page: what the screen says.
  String get pageDidNotOpen => ar
      ? 'الصفحة ما فتحتش. / The page did not open.'
      : 'The page did not open.';

  String get updateFailed => ar
      ? 'التحديث ما كملش. اتأكد من النت وجرب تاني.'
      : 'The update did not finish. Check the connection and try again.';

  String get preparing => ar ? 'بنجهّز التحديث…' : 'Preparing the update…';
  String get downloading => ar ? 'بينزّل التحديث…' : 'Downloading the update…';
  String get downloadFailed =>
      ar ? 'التنزيل ما كملش. اتأكد من النت وجرب تاني.' : 'The download did not finish. Check the connection and try again.';
  String get emptyFile =>
      ar ? 'الملف اللي نزل فاضي، فاتمسح. جرب تاني.' : 'The download was empty, so it was deleted. Try again.';
  String get notAnApk => ar
      ? 'الملف اللي نزل مش ملف تثبيت أندرويد، فاتمسح. جرب تاني.'
      : 'The downloaded file is not an Android package, so it was deleted. Try again.';

  String get installTitle => ar ? 'تثبيت النسخة الجديدة' : 'Install the new version';
  String get installBody => ar
      ? 'هيفتح مثبت أندرويد ويثبّت النسخة {v} مكان اللي عندك، وكل حاجة محفوظة زي ما هي.\n\n'
          'لو ظهر تحذير بلاي بروتكت اختار «تثبيت على أي حال»: التطبيق مش من متجر جوجل.'
      : 'Android\'s installer opens and puts version {v} in place of the one you '
          'have. Nothing is lost.\n\nIf Play Protect warns you, choose "Install '
          'anyway": the app does not come from the Play Store.';
  String get install => ar ? 'تثبيت' : 'Install';
  String get cancel => ar ? 'إلغاء' : 'Cancel';
  String get later => ar ? 'بعدين' : 'Later';
  String get opening => ar ? 'بيفتح المثبت…' : 'Opening the installer…';
  String get installFailed => ar
      ? 'التنزيل تم، بس مثبت أندرويد ما فتحش. افتح الملف من مدير الملفات.'
      : 'It downloaded, but the installer did not open. Open the file from your files app.';

  String get permTitle => ar ? 'التثبيت مش مسموح' : 'Installing is not allowed';
  String get permBody => ar
      ? 'أندرويد لازم يسمح للتطبيق إنه يثبّت تحديثاته. هفتح لك الإعدادات: '
          'فعّل «السماح من هذا المصدر»، وارجع اضغط «تحديث» تاني.'
      : 'Android has to allow this app to install its own updates. The settings '
          'screen opens next: turn on "Allow from this source", come back and '
          'tap Update again.';
  String get permOpen => ar ? 'افتح الإعدادات' : 'Open settings';
  String get permFailed => ar
      ? 'ما قدرتش أفتح الإعدادات. افتحها بإيدك: الإعدادات ← التطبيقات ← M.Shaban Staff ← تثبيت تطبيقات غير معروفة.'
      : 'Could not open the settings. Open them yourself: Settings → Apps → '
          'M.Shaban Staff → Install unknown apps.';

  String get pageError =>
      ar ? 'الصفحة ما فتحتش.' : 'The page did not open.';
  String get retry => ar ? 'حاول تاني' : 'Try again';
}
