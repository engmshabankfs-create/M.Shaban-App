#!/usr/bin/env bash
# CI patch for the generated Android project.
#
# `flutter create` regenerates android/ on every build, so everything the app
# needs on top of the template is applied here each time:
#   1. a fixed release signing key, so a new APK installs over the old one;
#   2. release lint off (AGP 9's lint crashes on this project's JavaDoc);
#   3. minSdk 24, which flutter_secure_storage needs;
#   4. the INTERNET permission, so links inside the tools (his site, GitHub,
#      the AI sites) can open normally;
#   5. a network security config that refuses cleartext everywhere: the
#      bundled web tools are served from an https asset origin inside the app
#      (see lib/tool_webview.dart), so nothing needs plain http;
#   6. MainActivity as a FlutterFragmentActivity, which local_auth needs.
set -euo pipefail

GRADLE="android/app/build.gradle.kts"
MANIFEST="android/app/src/main/AndroidManifest.xml"
test -f "$GRADLE" || { echo "missing $GRADLE"; exit 1; }
test -f "$MANIFEST" || { echo "missing $MANIFEST"; exit 1; }
test -f "key.properties" || { echo "missing key.properties"; exit 1; }
# The keystore is not in the tree any more: it is decoded from a repository
# secret into a temp folder before this runs, and key.properties points at it.
# Whichever path it names is the one that has to exist.
storefile=$(sed -n 's/^storeFile=//p' key.properties | tr -d '\r')
test -n "$storefile" || { echo "key.properties has no storeFile"; exit 1; }
test -f "$storefile" || { echo "the keystore key.properties names is not there: $storefile"; exit 1; }

python3 - "$GRADLE" <<'PY'
import re
import sys

gradle = sys.argv[1]
src = open(gradle).read()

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
        raise SystemExit('buildTypes block not found in ' + gradle)

    src = src.replace('    buildTypes {', block + '    buildTypes {', 1)
    src, replaced = re.subn(
        r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
        'signingConfig = signingConfigs.getByName("mshabanRelease")',
        src,
    )
    print('debug signing replaced:', replaced)

if 'checkReleaseBuilds' not in src:
    lint = '''    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
'''
    src = src.replace('    buildTypes {', lint + '    buildTypes {', 1)
    print('release lint disabled')

if 'minSdk = 24' not in src:
    src, n = re.subn(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 24', src)
    print('minSdk set to 24:', n)

open(gradle, 'w').write(src)
PY

XML_DIR="android/app/src/main/res/xml"
mkdir -p "$XML_DIR"
cat > "$XML_DIR/network_security_config.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
</network-security-config>
XML

python3 - "$MANIFEST" <<'PY'
import sys

path = sys.argv[1]
src = open(path).read()

if 'android.permission.INTERNET' not in src:
    perm = '    <uses-permission android:name="android.permission.INTERNET"/>\n'
    i = src.index('>') + 1
    src = src[:i] + '\n' + perm + src[i:]
    print('INTERNET permission added')

if 'networkSecurityConfig' not in src:
    src = src.replace(
        '<application',
        '<application\n        android:networkSecurityConfig="@xml/network_security_config"',
        1,
    )
    print('network security config wired in')

open(path, 'w').write(src)
PY

MAIN=$(find android -name MainActivity.kt | head -1)
test -n "$MAIN" || { echo "MainActivity.kt not found"; exit 1; }
PKG=$(grep -o '^package .*' "$MAIN" | head -1 | awk '{print $2}')
cat > "$MAIN" <<EOF
package $PKG

import io.flutter.embedding.android.FlutterFragmentActivity

// FlutterFragmentActivity (not FlutterActivity) is required by local_auth so
// the fingerprint prompt can be shown.
class MainActivity : FlutterFragmentActivity()
EOF
echo "MainActivity patched at $MAIN (package $PKG)"

echo "android project ready"
