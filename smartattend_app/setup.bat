@echo off
REM setup.bat - Windows version. Run from the smartattend_app folder in CMD / PowerShell.
if not exist backup mkdir backup
xcopy /E /I /Y lib backup\lib >nul
copy /Y pubspec.yaml backup\pubspec.yaml >nul
call flutter create --org com.smartattend --project-name smartattend_app --platforms android .
rmdir /S /Q lib
xcopy /E /I /Y backup\lib lib >nul
copy /Y backup\pubspec.yaml pubspec.yaml >nul
if exist test\widget_test.dart del test\widget_test.dart
python -c "p='android/app/src/main/AndroidManifest.xml';s=open(p).read();perms='    <uses-permission android:name=\"android.permission.INTERNET\"/>\n    <uses-permission android:name=\"android.permission.CAMERA\"/>\n    <uses-permission android:name=\"android.permission.ACCESS_FINE_LOCATION\"/>\n    <uses-permission android:name=\"android.permission.ACCESS_COARSE_LOCATION\"/>\n';s=s.replace('<application',perms+'    <application android:usesCleartextTraffic=\"true\"',1) if 'CAMERA' not in s else s;open(p,'w').write(s);print('manifest patched')"
call flutter pub get
call flutter build apk --release
echo APK: build\app\outputs\flutter-apk\app-release.apk
