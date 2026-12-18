#!/usr/bin/env bash
# Stable signing for the release APK.
#
# `flutter create` regenerates android/ on every CI build, so the Gradle signing
# config is patched here each time. Same key every build => a new APK installs
# straight over the previous one on the phone instead of being refused.
set -euo pipefail

GRADLE="android/app/build.gradle.kts"
test -f "$GRADLE" || { echo "missing $GRADLE"; exit 1; }
test -f "key.properties" || { echo "missing key.properties"; exit 1; }
test -f "android_build_key.jks" || { echo "missing android_build_key.jks"; exit 1; }

python3 - "$GRADLE" <<'PY'
import re
import sys

gradle = sys.argv[1]
src = open(gradle).read()
if 'mshabanRelease' in src:
    print('signing already patched')
    raise SystemExit(0)

props = {}
for line in open('key.properties'):
    line = line.strip()
    if line and not line.startswith('#') and '=' in line:
        key, value = line.split('=', 1)
        props[key.strip()] = value.strip()

block = '''    signingConfigs {
        create("mshabanRelease") {
            storeFile = file("../../android_build_key.jks")
            storePassword = "%s"
            keyAlias = "%s"
            keyPassword = "%s"
        }
    }
''' % (props['storePassword'], props['keyAlias'], props['keyPassword'])

if '    buildTypes {' not in src:
    raise SystemExit('buildTypes block not found in ' + gradle)

src = src.replace('    buildTypes {', block + '    buildTypes {', 1)
src, replaced = re.subn(
    r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
    'signingConfig = signingConfigs.getByName("mshabanRelease")',
    src,
)
print('debug signing replaced:', replaced)
open(gradle, 'w').write(src)
PY

echo "signing ready"
