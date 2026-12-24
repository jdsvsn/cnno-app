# Building the Android APK

## Release key (once)

The release key signs every version of the app. Android only installs an update if it is signed with the same key, so **back up the keystore and `android/key.properties` somewhere safe** (for example a private Google Drive folder). Never commit them; both are git-ignored.

```
keytool -genkeypair -v -keystore D:/cnno-keys/cnno-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias cnno
```

`android/key.properties`:

```
storePassword=...
keyPassword=...
keyAlias=cnno
storeFile=D:/cnno-keys/cnno-release.jks
```

Without `key.properties`, release builds fall back to the debug key.

## Build

```
flutter build apk --release --dart-define-from-file=emailjs.json
```

Output: `build/app/outputs/flutter-apk/app-release.apk`. Raise `version:` in `pubspec.yaml` (for example `1.0.1+2`) before each new build you share.

## Install on a phone

Send the APK (WhatsApp, Google Drive), open it on the phone and allow **Install unknown apps** for that app when asked. Android 8.0 or newer.
