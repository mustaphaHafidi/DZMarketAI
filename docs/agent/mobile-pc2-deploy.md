# PC2 Mobile Deploy

Updated: 2026-12-09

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

## Platform procedures

- Android build, upload and Play check: `mobile-deploy-android.md`.
- iOS Codemagic build, API trigger, build-number collision, App Store review: `mobile-deploy-ios-codemagic.md`.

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
