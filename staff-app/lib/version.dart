/// The version this build was made from.
///
/// CI passes the staff version (staff/src/core.js, CFG.version) with
/// --dart-define=APP_VERSION=..., and writes the same value into pubspec.yaml,
/// so the APK's own version name and the version the staff page shows are one
/// number. The update check compares the release notes against this value.
const String kAppVersion =
    String.fromEnvironment('APP_VERSION', defaultValue: '0.0.0');

/// The release the phone reads for updates: the staff app's own tag, separate
/// from the Windows staff release (staff-latest) and from the student app
/// (apk-latest).
const String kStaffApkReleaseApi =
    'https://api.github.com/repos/engmshabankfs-create/M.Shaban-App/releases/tags/staff-apk-latest';
