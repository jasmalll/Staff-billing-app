# Android release signing

Application ID stays `com.example.billing`, so installed apps are recognised as the same app.

## Before installing a newly signed APK on a phone with data
Android only updates an app when the new APK has the **same signing key** as the installed one.
Otherwise you must uninstall first, **which erases all local data**.

1. In the installed app: Settings > export backup. Keep the JSON file off the app (e.g. Drive).
2. Find the installed key: `apksigner verify --print-certs old.apk`. Compare with `keytool -list -v -keystore your.jks`.
3. If they differ: back up, uninstall, install, restore. Test on one phone first.

Earlier releases were debug-signed. If you still hold the exact `debug.keystore` that signed them,
using it keeps updates working, but it is a weak, publicly known password and Google Play rejects it.
Keys made on GitHub runners are normally discarded after each run.

## Create a key (once)
`keytool -genkeypair -v -keystore caterpro-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias caterpro`

Back up the file and passwords in two safe places. Never commit them.

## Local build
Create `android/key.properties` (git-ignored); use forward slashes in the path:

    storeFile=/absolute/path/caterpro-release.jks
    storePassword=...
    keyAlias=caterpro
    keyPassword=...

## GitHub Actions secrets
`ANDROID_KEYSTORE_BASE64` (`base64 -w0 caterpro-release.jks`), `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

## Required once: refresh the lock file
With Flutter 3.47.5 run `flutter pub get`, then commit `pubspec.lock`. CI uses
`--enforce-lockfile` and fails until you do.
