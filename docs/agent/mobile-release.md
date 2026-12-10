# Mobile Release Notes

Updated: 2026-11-19

Read this for Android/iOS release, Firebase, push, Codemagic, Play Console, TestFlight.

## Current Identities

- Android package: `com.dzmarket.app`.
- Android flavors: `dev`, `staging`, `prod`.
- iOS bundle id: `com.dzmarket.app`.
- Codemagic workflow: `DZMarket iOS TestFlight`.
- Codemagic build host: macOS, not this Windows machine.

## Runtime Inputs

Use variable names only; never expose values.

- `APP_FLAVOR`
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `FIREBASE_IOS_PLIST_BASE64`
- `GOOGLE_WEB_CLIENT_ID`
- `GOOGLE_IOS_CLIENT_ID`
- `ENABLE_ANALYTICS`
- `ENABLE_CRASHLYTICS`

## iOS Firebase And Push

- `GoogleService-Info.plist` configures the iOS app for Firebase.
- Real iOS push also requires Apple APNs configuration in Firebase Console.
- APNs `.p8` keys are Apple Developer keys; they are not App Store Connect signing keys.
- For DZMarket, the APNs key should be scoped to topic `com.dzmarket.app` when possible.
- Upload APNs key in Firebase Cloud Messaging for production before expecting TestFlight/App Store push.

## Android Firebase And Push

- Android uses FCM and the package `com.dzmarket.app`.
- Android production uses the `prod` flavor.
- For Play release, build an AAB, not only APK.
- Do not claim Play publication while Play Console shows review/pending status.

## Android Build Toolchain

- Flutter 3.47 requires Android Gradle Plugin (AGP) 8.11 or newer and Gradle
  8.14 or newer for this project. Keep `android/settings.gradle.kts` on AGP
  `8.11.2`, Kotlin `2.2.20`, and the wrapper on Gradle `8.14`; AGP 8.11
  supports this wrapper.
- The Android transform step needs a 4 GiB Gradle heap on this Windows build
  host. Keep the existing `android.enableJetifier=true`; do not disable it as
  a release-build workaround.
- Do not use `--android-skip-build-dependency-validation` for a release. A
  build must pass dependency validation before it can be installed or uploaded.
- `dev` is a separate package (`com.dzmarket.app.dev`). Before USB Google
  sign-in testing, register its Android OAuth client and the Dev signing
  certificate fingerprints in Firebase/Google Cloud; do not alter production
  OAuth settings for that task.

## Release Rules

- Increment build number before store redeploy.
- Keep user-requested marketing version unless App Store requires a higher version.
- Run targeted tests before build.
- Verify uploaded build in App Store Connect/TestFlight or Play Console before reporting complete.
- iOS IPA release build must be produced by Codemagic or a real Mac.

## Useful Checks

```powershell
flutter test
dart analyze
flutter build appbundle --release --flavor prod -t lib/main.dart
```

Codemagic iOS is configured in `codemagic.yaml`; confirm its build name/number before launching.

For Android production from Windows, prefer the guarded script:

```powershell
.\scripts\build_android_prod.ps1
```

This prevents a store build that boots without `SUPABASE_URL` or
`SUPABASE_ANON_KEY`.
