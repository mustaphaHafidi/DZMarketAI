# DZMarket Agent Notes

Updated: 2027-01-01

Purpose: keep future agent context small. Read only the file that matches the task.

Token rule: when a chat becomes long or mixed-topic, ask for or create a fresh 5-line handoff
and continue in a new thread. Do not reload old chat history unless the current task needs exact evidence.
Docs limits: one topic per file, 100 lines max, lines 150 chars max, `Updated:` date in the first 5 lines.

## Read Order

- Every task: read [`JOURNAL-IA.md`](../../JOURNAL-IA.md) first for shared status, open findings,
  and the latest verification; update its journal after the intervention.
- Admin, COD, transporteurs, jobs et conversations: read [admin-couriers-cod-audit-2026-09-08.md](admin-couriers-cod-audit-2026-09-08.md).
- New or unclear task: read this file, then `project-map.md`.
- Mobile build, Codemagic, TestFlight, Play Console, Firebase, APNs: read `mobile-release.md`.
- SEO, page marketing, Google Search Console et presence IA: read `marketing-seo.md`.
- ASO Android/iOS arabe et francais: read `store-aso-dzmarket.md`.
- PC2 mobile deployment (contract, secrets, Go/No-Go, smoke test): read `mobile-pc2-deploy.md`.
  - Android build and Play upload: `mobile-deploy-android.md`.
  - iOS Codemagic build, API trigger, App Store review: `mobile-deploy-ios-codemagic.md`.
- Hetzner, Supabase stack, prod logs, web deploy: read `server-ops.md`.
  - Disk space, technical logs kept 30 days, log archives: `server-logs.md`.
- Live messages, or adding a live table: read `realtime.md`.
- Web build artifacts, pre-deploy gate and web guard-rails: read `web-release.md`.
- SQL, RPC, schema, migrations, RLS: read `db-and-migrations.md`.
- Who can read or write what, file limits, API error log: read `access-rules.md`.
- Tests, USB checks, regression safety: read `qa-regression.md`.
- Vehicle category, structured fields and release acceptance: read `vehicle-release.md`.
- Recent bugs and release cautions: read `known-issues.md`.
- Open items for the next release (current status + numbered items): read `next-release-follow-ups.md`.
  - Watch list, planned work, admin supervision: `follow-ups-roadmap.md`.
  - Android fixes of Nov 2026: `follow-ups-fixes-android.md`.
  - Text direction FR/AR and chat timestamp fixes: `follow-ups-fixes-text.md`.
  - Listing description newline bug: `follow-ups-description-newline.md`.
  - Release history: `release-log-mobile-1-0-10.md`, `release-log-web-2026-11.md`.
  - Vehicles category history: `vehicle-history-1.md`, `vehicle-history-2.md`, `vehicle-history-3.md`.
- Old documentation cleanup decisions: read `doc-inventory.md`.
- Agent workflow, commits, pushes, and doc hygiene: read `workflow-rules.md`.
- Autonomous milestone loop contract: read `loop-engineer.md`.

## Code Paths

Start from the matching row; paths are relative to the repo root.

- Admin, COD, carriers: `lib/src/features/admin`, `lib/src/features/orders`, `lib/src/features/tracking`,
  `supabase/functions/validate-courier`, `supabase/functions/create_shipment`.
- Listings and vehicles: `lib/src/features/listings`, `supabase/functions/moderate-content`.
- Chat and push: `lib/src/features/chat`, `lib/src/features/notifications`, `supabase/functions/job-runner`.
- DB, RPC, RLS: `supabase/migrations`.
- Mobile release: `codemagic.yaml`, `android/`, `ios/`, `scripts/build_android_prod.ps1`,
  `tools/upload_play_bundle.py`.
- Web, SEO, marketing page: `web/`, `lib/src/features/marketing`.
- Tests and quality gate: `test/`, `scripts/run_quality_gate.ps1`.

## Rules

- Treat live repo files as source of truth over old handovers.
- Do not load old Codex JSONL sessions wholesale. Search targeted excerpts only.
- For simple advice, avoid repo reads, screenshots, browser control, and broad audits unless the user explicitly asks for verification.
- Preserve unrelated dirty worktree changes.
- Never commit or print secrets: API keys, service-role keys, `.p8`, plist contents, keystores, passwords.
- Prefer narrow fixes plus targeted tests before any release.
- If behavior, deployment, tests, or operational process changes, update the smallest matching file in this folder before commit/push.
