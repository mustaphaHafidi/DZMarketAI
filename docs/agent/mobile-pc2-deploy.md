# PC2 Mobile Deploy

Use this when a second PC or agent prepares a DZMarket mobile release.

## Strict PC2 Contract

PC2 must treat mobile deployment as a production operation:

- Do not deploy from a dirty worktree. Run `git status --short --branch` first.
- Do not deploy from a local-only commit. Push the exact commit before store upload.
- Do not upgrade Flutter, Xcode, Gradle, Android Gradle Plugin, or Kotlin during a hotfix unless a verified compatibility blocker requires it.
- Do not change app ids, bundle ids, signing files, Firebase projects, or Supabase URLs.
- Do not build production Android with plain `flutter build appbundle`.
- Do not pass `test/test_env.json` directly to Flutter production builds.
- Do not print secret values, raw plist content, service account JSON, `.p8`, `.p12`, or dart-defines.
- Stop if a required secret/file is missing. Report the missing name only.

The only approved Android production build entrypoint on PC2 is
`.\scripts\build_android_prod.ps1`.

## Golden Rule

Never build Android or iOS without production dart defines. A build without
`SUPABASE_URL` and `SUPABASE_ANON_KEY` starts with the bootstrap error
`Configuration manquante`.

Do not upgrade release tooling during a store hotfix unless the release task
explicitly requires it. Tooling-only upgrades must be tested separately.

## Android From Windows

1. Pull the latest repository state.
2. Verify the worktree is clean:

```powershell
git status --short --branch
```

3. Verify `test/test_env.json` exists locally and is not committed.
4. Verify these keys are present, without printing values:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `GOOGLE_WEB_CLIENT_ID`
5. Increment the build number only. Keep the marketing version unless requested.
6. Run checks:

```powershell
dart analyze
flutter test
```

7. Build with the guarded script:

```powershell
.\scripts\build_android_prod.ps1
```

The script creates and clears a temporary whitelisted dart-define file under
`build/`, excluding test users, test passwords, courier test secrets, and other
fixtures.

For an Android USB smoke test only, use the same guarded entrypoint to create a
signed release APK. Do not upload this APK to Play:

```powershell
.\scripts\build_android_prod.ps1 -Artifact apk
```

Do not install this local APK over an app installed from Google Play: Play App
Signing uses a different device signature and Android will correctly refuse the
update. Use a clean test device/profile for USB smoke tests, or upload the AAB
to the Play internal-testing track and test the Play-signed build. Never
uninstall a production user app merely to bypass this safeguard.

Current PC2 tooling note: Flutter 3.47.2 is verified with Gradle 8.14, AGP
8.11.2 and Kotlin 2.2.20. The guarded script must pass Flutter dependency
validation; never add `--android-skip-build-dependency-validation` to a
release command. The Windows host needs a 4 GiB Gradle heap for the Android
transform step.

8. Upload the generated AAB with the Play service account JSON stored outside
   the repo:

```powershell
python .\tools\upload_play_bundle.py `
  --package-name com.dzmarket.app `
  --aab .\build\app\outputs\bundle\prodRelease\app-prod-release.aab `
  --service-account-json C:\Users\ssloc\Secrets\dzmarket-play-service-account.json `
  --track production `
  --status completed
```

If Python Google libraries are missing, install them locally:

```powershell
python -m pip install --user google-api-python-client google-auth
```

9. Verify Google Play reports the new version code on the intended track before
   telling the user Android is deployed.

## iOS From Codemagic

1. Do not try to build the final App Store IPA locally on Windows.
2. Keep the same marketing version as Android unless App Store requires more.
3. Increment `APP_BUILD_NUMBER` in `codemagic.yaml`.
4. Commit and push the exact source state.
5. Confirm Codemagic group `dzmarket_secrets` has non-empty values for:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `FIREBASE_IOS_PLIST_BASE64`
   - `GOOGLE_WEB_CLIENT_ID`
   - `GOOGLE_IOS_CLIENT_ID`
6. Confirm iOS signing still has Push Notifications entitlement and a valid
   App Store provisioning profile.
7. Start workflow `DZMarket iOS TestFlight` from `main`.
8. Wait for Codemagic upload to finish, then verify the build in TestFlight.

### Triggering and watching the build through the API (verified 2026-11-19)

The workflow id to pass to the API is the YAML key under `workflows:` in
`codemagic.yaml` (currently `ios-testflight`), not the human-readable
`name:` field. The app id does not change between releases — look it up
once with `GET /apps` if forgotten, never guess it.

```powershell
# 1) Load the token from the Windows user env var — never print it, never ask for it
$env:CODEMAGIC_API_TOKEN = [Environment]::GetEnvironmentVariable('CODEMAGIC_API_TOKEN','User')
if ([string]::IsNullOrWhiteSpace($env:CODEMAGIC_API_TOKEN)) { throw 'CODEMAGIC_API_TOKEN absent' }
$headers = @{ "x-auth-token" = $env:CODEMAGIC_API_TOKEN }

# 2) Find the app id (DZMarketAI) if not already known
$apps = Invoke-RestMethod -Method Get -Uri "https://api.codemagic.io/apps" -Headers $headers
$apps.applications | Where-Object { $_.appName -like "*DZMarket*" } |
  Select-Object _id, appName

# 3) Trigger the build
$body = @{ appId = "<APP_ID>"; workflowId = "ios-testflight"; branch = "main" } | ConvertTo-Json
$result = Invoke-RestMethod -Method Post -Uri "https://api.codemagic.io/builds" `
  -Headers $headers -ContentType "application/json" -Body $body
$result.buildId

# 4) Poll until terminal (run this with run_in_background — a full build takes 10-20+ min)
$terminal = @("finished","failed","canceled","cancelled","timeout")
do {
  Start-Sleep -Seconds 30
  $b = Invoke-RestMethod -Method Get -Uri "https://api.codemagic.io/builds/$($result.buildId)" -Headers $headers
} while ($terminal -notcontains $b.build.status)
$b.build.status
$b.build.appStoreConnectTasks   # "finished" with no errorMessage = actually in TestFlight
```

A `finished` top-level build status only means the pipeline ran to
completion — check `buildActions` (per-step status) and
`appStoreConnectTasks` separately; a build can finish `failed` specifically
at the `Publishing` step while `Build IPA` succeeded.

### Build-number collision across platforms (hit 2026-11-19, costs a wasted build)

Apple's App Store Connect rejects re-uploading an IPA whose build number
was already accepted for that version string, **even if the source code
changed** — the error surfaces as a generic `"Publishing failed ... Failed
to publish <app>.ipa to App Store Connect."` with no further detail from
the Codemagic API. This repo keeps Android `versionCode` and iOS
`CFBundleVersion` numerically identical by convention (`pubspec.yaml`
`version:` and `codemagic.yaml` `APP_BUILD_NUMBER` both read the same
number), but **Google Play and App Store Connect track build-number reuse
independently** — one store accepting a number says nothing about the
other. Before trusting a build number is still free on iOS specifically:

```powershell
# List recent iOS TestFlight builds and check which commit/build number already succeeded
$builds = Invoke-RestMethod -Method Get `
  -Uri "https://api.codemagic.io/builds?appId=<APP_ID>&workflowId=ios-testflight" -Headers $headers
$builds.builds | Select-Object -First 5 _id, status, startedAt, finishedAt
```

If a prior successful build already used the current `APP_BUILD_NUMBER`
and new commits have landed on `main` since that build's commit, iOS needs
its own incremented build number (e.g. Android stays `49`, iOS moves to
`50`) to carry the new code to TestFlight — **always ask the founder before
bumping**, even when the only reason is this collision, since it breaks the
usual Android/iOS number parity.

### App Store review submission (verified 2026-12-08)

No App Store Connect key is needed on the PC. After `ios-testflight` has
uploaded the build, trigger the workflow `ios-app-store-review` the same way
(`workflowId = "ios-app-store-review"`), only when the founder asked to publish
on the App Store. First set its `APP_BUILD_NAME` / `APP_BUILD_NUMBER` and the
release notes in `scripts/ios_submit_review.py`, then commit and push. It
releases automatically after approval. The proof is the step log line
`RESULTAT version <x> : WAITING_FOR_REVIEW`, not the `finished` build status.

## Required Secrets Checklist

Check presence only, never values:

- Android Play service account JSON outside the repo.
- Android keystore and `key.properties` outside commits unless already ignored.
- `test/test_env.json` local-only source for production-safe whitelisted values.
- Codemagic API token local-only if API triggering is needed.
- App Store Connect integration already configured in Codemagic.
- Firebase iOS plist base64 stored in Codemagic, not committed.

## Go / No-Go

Never run a raw Flutter Android command containing
`--dart-define-from-file` in an interactive terminal: Gradle can echo encoded
defines. Use `scripts/build_android_prod.ps1` for release artifacts and keep
test-environment builds in sanitized logs only. A successful build is not a
deployment and is never evidence of an installed, working app.

GO only when all are true:

- `dart analyze` passes.
- `flutter test` passes.
- Android was built with `.\scripts\build_android_prod.ps1`.
- Play upload confirms the expected new version code.
- Codemagic validation, signing, IPA build, and publishing steps succeed.
- Android or iOS opens past bootstrap after install/update.

NO-GO if any are true:

- `Configuration manquante` appears on Android or iOS.
- A required env var or signing file is missing.
- Store rejects a reused version code/build number.
- PC2 changed tooling versions during the release.
- Raw secrets appeared in logs. Rotate exposed secrets before continuing.

## Manual Smoke Test

After Android install/update, verify the app opens past bootstrap. Then test:

- Google login.
- Home listing load.
- Contact seller with an actual message.
- Order with delivery choice.
- Chat room and automatic order message.
- Push notification on Android and iOS physical devices.

If any smoke test fails, stop release rollout and document the exact build
number, device, and failing action.
