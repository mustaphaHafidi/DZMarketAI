# Server Logs And Disk

Updated: 2027-01-01

Read this before freeing disk space on the app server or touching the technical logs.

## Container logs

- Rotation: `/etc/logrotate.d/docker-containers` (250 MB, 10 files, copytruncate), since 2026-12-24.
  Earlier logs: `/opt/supabase/backups/container-logs-20261224/` (compressed).

## Technical logs database

- Database `_supabase`, schema `_analytics`, one table `log_events_<id>` per source (names in `_analytics.sources`).
  It holds no app data. Logflare has no retention of its own for PostgreSQL.
- Kept 30 days since 2027-01-01 (founder decision): `/usr/local/bin/dzmarket-log-retention`, cron 03:10 server time,
  source in `infra/hetzner/logs/`. Log: `/var/log/dzmarket-log-retention.log`, one line per night.
- It deletes 20 000 rows at a time and stops when a slot of the app database (`postgres`) is 1 GB late: Realtime reads
  the same write log, and PostgreSQL drops a slot more than 4 GB late. Keep both limits when changing the script.
- The `cainophile_*` slot belongs to the log service, is temporary and never catches up (about 290 MB a day):
  do not count it, or the cleanup stops every night.
- A failed run adds one row to `app_errors` (code `log_retention_failed`) and resumes the next night.
  It does not cover a dead cron service.
- Deleting does not shrink the files: the space is reused. Measured growth: about 37 MB a day.

## Archives

Private bucket `dzm-log-archives` on the storage server. They contain e-mail and IP addresses: never copy them elsewhere.

- `api-gateway-logs-20261224.dump`: API gateway logs up to 2026-12-24 (`pg_restore --data-only`).
- `logs-before-20261203/<table>.copy.gz`: the other logs from 2026-02-14 to 2026-12-03, 2 039 292 rows.
  Read back: `zcat <file> | psql -d _supabase -c "copy _analytics.<table>(id, body, event_message, timestamp) from stdin"`.

## Disk

- `docker system df` does not show what fills the disk: check the database volume and the database sizes.
  `_supabase` was 37 GB of 58 GB on 2026-12-24.
- Emptying a log table deletes history for good: ask the founder first.
