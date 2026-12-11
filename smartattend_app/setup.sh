#!/usr/bin/env bash
# setup.sh - one-shot Android project generation + APK build (macOS / Linux / Git-Bash)
# Requires: Flutter SDK (flutter doctor OK) and Android SDK.
set -e
cd "$(dirname "$0")"

# 1) generate the android/ platform folder without touching our lib/ and pubspec
mkdir -p /tmp/sa_backup && cp -r lib pubspec.yaml /tmp/sa_backup/
flutter create --org com.smartattend --project-name smartattend_app --platforms android .
rm -rf lib && cp -r /tmp/sa_backup/lib . && cp /tmp/sa_backup/pubspec.yaml .
rm -f test/widget_test.dart

# 2) patch AndroidManifest: internet + camera permissions, allow http:// to your PC
python3 - << 'PY'
p = "android/app/src/main/AndroidManifest.xml"
s = open(p).read()
perms = ('    <uses-permission android:name="android.permission.INTERNET"/>\n'
         '    <uses-permission android:name="android.permission.CAMERA"/>\n'
         '    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\n'
         '    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n'
         '    <uses-feature android:name="android.hardware.camera" android:required="false"/>\n')
if "android.permission.CAMERA" not in s:
    s = s.replace("<application", perms + "    <application", 1)
if "usesCleartextTraffic" not in s:
    s = s.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
s = s.replace('android:label="smartattend_app"', 'android:label="SmartAttend"')
open(p, "w").write(s)
print("AndroidManifest.xml patched")
PY

# 3) build
flutter pub get
flutter build apk --release
echo
echo "APK ready:  build/app/outputs/flutter-apk/app-release.apk"
