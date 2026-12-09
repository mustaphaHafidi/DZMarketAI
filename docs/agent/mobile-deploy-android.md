# PC2 Mobile Deploy - Android from Windows

Updated: 2026-12-09. Moved verbatim from mobile-pc2-deploy.md (English). Contract and Go/No-Go: mobile-pc2-deploy.md.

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
