# Android camera fix

The source package intentionally keeps the generated Flutter `android/` folder out of the ZIP. Run `setup.bat` from this folder once. It creates the Android project, preserves `lib/` and `pubspec.yaml`, adds camera/location permissions, and builds the APK.

From Windows Command Prompt:

```cmd
cd /d "C:\path\to\smart_attendance_portal\smartattend_app"
setup.bat
```

The generated manifest must contain these permissions above `<application>`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.CAMERA" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```

The new scanner also requests `Permission.camera` at runtime and starts `MobileScannerController` explicitly. After installing the new APK, uninstall the old SmartAttend app first so Android does not keep the old permission state.

```cmd
flutter clean
flutter pub get
flutter build apk --release
```

Install:

```text
build\app\outputs\flutter-apk\app-release.apk
```

Then allow Camera and Location. If Camera is still unavailable, open Android Settings → Privacy and enable the global Camera access switch. The scanner now displays the underlying startup error instead of hiding it.
