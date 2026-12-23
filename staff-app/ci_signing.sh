#!/usr/bin/env bash
# CI patch for the generated Android project of the staff app.
#
# `flutter create` regenerates android/ on every build, so everything the app
# needs on top of the template is applied here each time:
#   1. the fixed release signing key, so a new APK installs over the old one -
#      the same key the student app is signed with, which is what makes the
#      in-app update possible at all;
#   2. release lint off: it is not this build's job and it has broken the
#      release step before;
#   3. the app's own name on the launcher;
#   4. INTERNET, for Firebase and GitHub, and REQUEST_INSTALL_PACKAGES, without
#      which Android refuses to open the installer for the APK the app
#      downloads itself, and USE_BIOMETRIC for the fingerprint prompt the lock
#      screen asks the system for;
#   5. MainActivity.kt, which carries the two answers the update button needs
#      (can this app install packages, and where is the switch).
set -euo pipefail

GRADLE="android/app/build.gradle.kts"
MANIFEST="android/app/src/main/AndroidManifest.xml"
KT="android/app/src/main/kotlin/com/mshaban/staff/MainActivity.kt"

test -f "$GRADLE" || { echo "missing $GRADLE"; exit 1; }
test -f "$MANIFEST" || { echo "missing $MANIFEST"; exit 1; }
test -f "key.properties" || { echo "missing key.properties"; exit 1; }
test -f "platform/MainActivity.kt" || { echo "missing platform/MainActivity.kt"; exit 1; }

storefile=$(sed -n 's/^storeFile=//p' key.properties | tr -d '\r')
test -n "$storefile" || { echo "key.properties has no storeFile"; exit 1; }
test -f "$storefile" || { echo "the keystore key.properties names is not there: $storefile"; exit 1; }

python3 - "$GRADLE" <<'PY'
import re
import sys

path = sys.argv[1]
src = open(path).read()

if 'mshabanRelease' not in src:
    props = {}
    for line in open('key.properties'):
        line = line.strip()
        if line and not line.startswith('#') and '=' in line:
            key, value = line.split('=', 1)
            props[key.strip()] = value.strip()

    block = '''    signingConfigs {
        create("mshabanRelease") {
            storeFile = file("%s")
            storePassword = "%s"
            keyAlias = "%s"
            keyPassword = "%s"
        }
    }
''' % (props['storeFile'], props['storePassword'], props['keyAlias'], props['keyPassword'])

    if '    buildTypes {' not in src:
        raise SystemExit('buildTypes block not found in ' + path)
    src = src.replace('    buildTypes {', block + '    buildTypes {', 1)
    src, replaced = re.subn(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = signingConfigs.getByName("mshabanRelease")',
        src,
    )
    if not replaced:
        raise SystemExit('the release build type is not signed with debug= in ' + path)
    open(path, 'w').write(src)
    print('signed the release build with mshabanRelease')
else:
    print('signing already present')

src = open(path).read()
if 'checkReleaseBuilds' not in src:
    lint = '''    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
'''
    if '    buildTypes {' not in src:
        raise SystemExit('buildTypes block not found in ' + path)
    src = src.replace('    buildTypes {', lint + '    buildTypes {', 1)
    open(path, 'w').write(src)
    print('release lint off')
else:
    print('lint already off')
PY

python3 - "$MANIFEST" <<'PY'
import re
import sys

path = sys.argv[1]
src = open(path).read()
src = re.sub(r'android:label="[^"]*"', 'android:label="M.Shaban Staff"', src, count=1)
if 'android.permission.INTERNET' not in src:
    src = re.sub(
        r'(<manifest[^>]*>)',
        r'\1\n    <uses-permission android:name="android.permission.INTERNET" />\n'
        '    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />\n'
        '    <uses-permission android:name="android.permission.USE_BIOMETRIC" />',
        src, count=1)
open(path, 'w').write(src)
for p in ('android.permission.INTERNET', 'android.permission.REQUEST_INSTALL_PACKAGES',
          'android.permission.USE_BIOMETRIC'):
    if p not in open(path).read():
        raise SystemExit('the manifest is missing ' + p)
print('manifest: name and both permissions in place')
PY

mkdir -p "$(dirname "$KT")"
cp platform/MainActivity.kt "$KT"
grep -q 'm.shaban.staff/install' "$KT" || { echo "MainActivity does not carry the install channel"; exit 1; }

# The template's own widget test names the counter app that is not here.
rm -f test/widget_test.dart

echo "--- build.gradle.kts signing block ---"
grep -n 'mshabanRelease\|checkReleaseBuilds' "$GRADLE" | head
echo "--- manifest permissions ---"
grep -oE 'android.permission.[A-Z_]+' "$MANIFEST" | sort -u
