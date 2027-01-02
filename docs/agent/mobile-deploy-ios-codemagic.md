# PC2 Mobile Deploy - iOS from Codemagic

Updated: 2027-01-02. Moved verbatim from mobile-pc2-deploy.md (English). Contract and Go/No-Go: mobile-pc2-deploy.md.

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

The workflow id to pass to the API is the YAML key under `workflows:` in `codemagic.yaml` (currently `ios-testflight`),
not the human-readable `name:` field. The app id never changes — look it up with `GET /apps`, never guess it.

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

A `finished` top-level build status only means the pipeline ran to completion — check `buildActions` (per-step status)
and `appStoreConnectTasks` separately; a build can finish `failed` at `Publishing` while `Build IPA` succeeded.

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

If a prior successful build already used the current `APP_BUILD_NUMBER` and new commits have landed on `main` since,
iOS needs its own incremented build number (e.g. Android stays `49`, iOS moves to `50`) — **always ask the founder
before bumping**, even for this collision only, since it breaks the usual Android/iOS number parity.

### Crash symbols (dSYM), since 1.0.14

- Without them Crashlytics cannot read an iPhone crash. Missing for 1.0.11 (found with 3 waiting events), sent afterwards
  for 1.0.11 and 1.0.13. 1.0.12 was never released on iPhone.
- Lost file: rebuild the same commit, version and number with the same Flutter and Xcode. Checked on 1.0.13: same
  identifier. Do it on a branch without the `publishing` block. If a tool has changed, the identifier differs; the IPA
  then still holds the names (`Symbols/<UUID>.symbols`), which can be converted into a dSYM.
- The step `Keep and upload crash symbols (dSYM)` keeps a zip in the build files, then uploads. It never blocks a release,
  so after each iPhone build read its log line `dSYM upload finished`.
- "0 issue" on iPhone means nothing while the `dSYMs` tab of Crashlytics lists a missing file.

### App Store review submission (verified 2026-12-08)

No App Store Connect key is needed on the PC. After `ios-testflight` has
uploaded the build, trigger the workflow `ios-app-store-review` the same way
(`workflowId = "ios-app-store-review"`), only when the founder asked to publish
on the App Store. First set its `APP_BUILD_NAME` / `APP_BUILD_NUMBER` and the
release notes in `scripts/ios_submit_review.py`, then commit and push. It
releases automatically after approval. The proof is the step log line
`RESULTAT version <x> : WAITING_FOR_REVIEW`, not the `finished` build status.
