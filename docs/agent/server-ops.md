# Server Ops Notes

Updated: 2027-01-02

Read this for production checks, Supabase self-hosting, Hetzner, web deploy, and logs.

## Scope

- Production web/API is served from the DZMarket Hetzner app server.
- The stack uses Caddy and self-hosted Supabase containers.
- Do not assume nginx.
- Do not print secrets from `.env`, service role keys, Firebase service accounts, or JWT secrets.

## Safe Flow

1. Identify target: app/API/logs, DB, or storage.
2. Verify SSH with the configured key.
3. Run read-only health/log queries first.
4. Take backup or capture current state before changing production config.
5. Restart only the minimum required service.

## Reboots

Done on all three servers on 2026-12-25 (app outage 60 s, storage and database under 45 s).
App server again on 2027-01-01 with all updates, Docker 29.10 included (39 s; quietest: 04h-06h, then 12h).
Docker goes second, alone: hold its packages, upgrade the rest, check, then Docker, check, then reboot.
Previous Docker versions: `/opt/supabase/backups/docker-versions-before-20270101.txt`.

- Server time is Africa/Algiers, so cron times such as 02:40 are Algiers time.
- Order: database server, storage server, app server. One at a time, check before the next.
- Before: run `dzmarket-db-backup`; note the public HTTP codes and one product image.
- After: `systemctl is-system-running` is `running`; on the app server 13 containers are healthy,
  `caddy` and `cron` are active; on storage `minio` is up (if it is not, `docker start minio`).
- A few 502 answers during the first seconds of the app server start are expected.
- Last done 2027-01-01, all three (kernel 6.8.0-163, 0 update left). Outage seen from outside: app server
  39 s, storage about 30 s without photos (plus a blip while Docker updates), database server none.
- Storage: MinIO data is `/data/minio` on the system disk. The 100 GB volume is empty and unmounted
  since 2026-12-25 (its `fstab` line is commented; copy in `/etc/fstab.before-volume-20261225`).

## External Monitoring

- Main alert since 2027-01-02: `dzm-db-01` checks site, sign-in, database, one photo and certificates every 5 minutes.
  Source: `infra/surveillance/`. Three tries over 90 s, then one e-mail to the DZMarket contact address, a reminder
  every 6 hours and one message when everything answers again. Nothing installed on the app server.
- On the server: `/opt/dzmarket-surveillance/`, mail settings in `/etc/dzmarket-surveillance/mail.env` (root only,
  copied from the app server `.env`: copy them again if the SMTP password changes).
- Check: `systemctl list-timers dzmarket-surveillance.timer` and `journalctl -u dzmarket-surveillance -n 20`.
  Stop: `systemctl disable --now dzmarket-surveillance.timer`.
- `.github/workflows/surveillance.yml` stays as a second look from GitHub (planned every 30 minutes, really 4 runs a day).
- GitHub stops scheduled runs of a public repository after 60 days without activity: re-enable it in Actions.

## Common Read-Only Checks

- Use the configured DZMarket Hetzner SSH key and host from the local operator notes.
- Check container health before changes.
- Wrap every `docker logs` in `timeout 60`. On 2026-12-17, 11 orphaned readers
  from old agent sessions kept dockerd at ~170 % CPU (1 % once stopped).
  Before ending log work: `pgrep -fa '^docker logs'` must print nothing.
- Check `https://app.dzmarket.pro` and `https://api.dzmarket.pro` headers before and after deploy.

## Database Backups

- The database runs in the `supabase-db` container on the app server (database
  `postgres`). `_supabase` holds only analytics logs.
- Automatic since 2026-12-24, 02:40 server time: `/usr/local/bin/dzmarket-db-backup`
  (source and cron file in `infra/hetzner/backup/`). Log: `/var/log/dzmarket-db-backup.log`.
- Database: 7 days in `/opt/supabase/backups/daily/`, 30 days in the `dzm-db-backups` bucket.
  User files: copied to `/opt/supabase/backups/files/` (never removed there).
- Restore verified 2026-12-24 in a throwaway container: 63 tables, identical row counts.
  Strip `PASSWORD ...` from the globals file when restoring into a test container.
- Alert (tested 2026-12-24): at 03:40, `dzmarket-db-backup check` adds one row to
  `app_errors` (admin error list, code `db_backup_missing`) when no full run succeeded
  for 26 h. It does not cover a dead cron service or server: check the log then.
- Third copy, outside Hetzner, since 2027-01-01: scheduled task `DZMarket copie sauvegarde` on
  the founder's PC, 12:30 daily, folder `C:\dzm-backups` (source `infra/hetzner/backup/copie-pc.ps1`,
  log `copie.log`). Database: 14 copies, encrypted for that Windows account only, hash checked.
  Listing and profile photos: weekly. Read one back: `copie-pc.ps1 -Restore <file> -Out <file>`.

## Edge Function Smoke Test

- `ssh root@<app> 'bash -s' < scripts/smoke_edge_functions.sh` before and after
  deploying functions; outputs must be identical. Creates and deletes one account.

## Push Diagnostics

Check whether the problem is token registration or FCM/APNs delivery:

- `device_tokens` has no `ios`: app/device did not register an iOS FCM token.
- `notification_events.push_error = no_device_tokens`: no push send attempted.
- `THIRD_PARTY_AUTH_ERROR` or `APNS_AUTH_ERROR`: Firebase/APNs setup problem.
- `UNREGISTERED`: stale token; backend should remove it.

## Deploy Safety

- Prefer exact source state, then deploy artifact from that state.
- Do not mix unrelated local worktree changes into a deploy.
- Before transfer, verify that `claude-deploy` can create a directory under
  `/var/www/dzmarket-web-releases/`. If its ACL blocks that staging path, do
  not attempt a partial swap; use the configured root operator only for the
  same documented atomic release and rollback flow.
- Never copy local secrets into tracked docs.
- On every web deploy, replace the old web files only after the new artifact is ready.
- Keep the active `/var/www/dzmarket-web` and exactly **one** rollback directory
  (the one from the deploy just performed). This instruction already existed
  in prose but was not being followed in practice — as of 2026-10-13 the
  server had 3 rollback dirs and 1 orphaned staged release left over from
  past deploys (~160MB+53MB dead weight). Treat the checklist below as the
  literal steps, run every time, not an aspiration:
  1. Before swapping in the new release, list existing
     `/var/www/dzmarket-web-rollback-*` dirs. Delete all but the one that is
     about to become the newest (i.e. delete every rollback dir that already
     existed before this deploy started).
  2. After the swap, confirm `/var/www/dzmarket-web-releases/` is empty (the
     rename into `/var/www/dzmarket-web` should consume it, not copy it) —
     if a stale timestamped dir is still sitting there from a previous
     deploy, remove it.
  3. Delete the uploaded archive from `/tmp/` (`/tmp/dzmarket-web*.tar.gz`,
     `/tmp/dzmarket-web*.zip`) right after extraction succeeds, not "later."
  4. Only after the new deploy is verified healthy (5 URL checks pass,
     `config.json` intact) should step 1's deletions actually run — never
     delete the *only* rollback before the new build is confirmed good.
- Locally (this repo, not the server): delete `dzmarket-web-deploy-*.tar.gz`
  / `.zip` packaging artifacts from the repo root and one-off
  `build/deploy-web-*.sh` / `finish-deploy-web-*.sh` scripts once a deploy
  is done and verified — they are gitignored, fully regenerable, and
  otherwise accumulate (23MB+ each) on a machine with limited free disk.
- Preserve the production `/var/www/dzmarket-web/config.json` runtime config when
  the local build does not contain it; never replace it with an example file.
- Serve `www.dzmarket.pro` and `app.dzmarket.pro` from the same artifact while
  keeping their host-specific behavior in the Flutter router; do not redirect
  the marketing root to the app root.
- Never remove Supabase volumes, `/opt/supabase/docker/volumes`, DB files, buckets, uploads, `.env` files,
  keys, or active containers as part of routine cleanup.
  Docker images on `dzm-app-01` were checked 2026-10-13: all 13 images were
  100% active (0% reclaimable) — there was no dangling-image bloat to clear.
  Re-check with `docker system df` before ever running `docker image prune`;
  only prune if it reports non-zero `RECLAIMABLE`.

## job-runner

- Lance chaque minute par `/etc/cron.d/dzmarket-job-runner` (dzm-app-01) ;
  dernier resultat : `/var/log/dzmarket-job-runner-last.json`. Ne pas ajouter
  un second declencheur GitHub.
- Colis anciens : interroges une fois par heure apres 14 jours, une fois par jour apres 60 jours.
- Rappels deja envoyes : plus renvoyes. Test : `supabase/tests/job_runner_polling_test.mjs`.
- Deploiement : sauvegarder puis remplacer
  `volumes/functions/job-runner/index.ts` (fins de ligne LF). Pris en compte
  en une minute, sans redemarrage. Retour arriere : recopier la sauvegarde.

## create_shipment

- Deploiement : sauvegarder puis remplacer `volumes/functions/create_shipment/index.ts`
  (ecrire a cote puis `mv`, fins de ligne CRLF). Pris en compte en une minute, sans redemarrage.
  Version d'avant le 24/12 : `/opt/supabase/backups/create-shipment-20261224/index.ts.before`.
- Verifier avant : demarrer la nouvelle version dans un conteneur jetable de la meme image,
  `--network none`, fausses cles, cache `/root/.cache/deno` copie (memes bibliotheques).
- Regles a ne pas casser : liens d'etiquette signes seulement dans `labels/<vendeur>/` ;
  livraison gratuite, assurance et echange seulement si l'annonce les offre.
- Test : `supabase/tests/create_shipment_checks_test.mjs` (commandes en tete du fichier).

## Logs and disk

- Container logs, technical logs (30 days), archives and disk checks: read `server-logs.md`.
