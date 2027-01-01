#!/usr/bin/env bash
# Nightly limit on the Supabase technical logs, installed on the app server as
# /usr/local/bin/dzmarket-log-retention. Deletes for good the rows older than KEEP_DAYS.
# Only the _analytics.log_events_<id> tables of the _supabase database are touched: no app data there.
# Small batches: a large delete at once could delay Realtime, which reads the same write log.
# Only the slots of the app database count: the log service's own slot is always late, by design.
# Freed space is reused by the next logs; the files on disk do not shrink.
set -euo pipefail
KEEP_DAYS=30
BATCH=20000
MAX_LAG_MB=1024
CONTAINER=${CONTAINER:-supabase-db}
ts=$(date +%Y%m%d-%H%M%S)

sql() { docker exec "$CONTAINER" psql -U supabase_admin -d "$1" -qAtv ON_ERROR_STOP=1 -c "$2" </dev/null; }

exec 9>"/run/lock/dzmarket-log-retention-$CONTAINER.lock"
flock -n 9 || { echo "$ts skip: already running"; exit 0; }

# A failed run resumes the next night; it also adds one row to the admin error list.
on_exit() {
  rc=$?
  [ "$rc" -eq 0 ] && return
  echo "$ts FAIL: exit $rc"
  sql postgres "insert into public.app_errors(platform, message, context) values ('server',
    'Journaux techniques DZMarket : le nettoyage de nuit a échoué',
    jsonb_build_object('code', 'log_retention_failed', 'log', '/var/log/dzmarket-log-retention.log'))" || true
}
trap on_exit EXIT

tables=$(sql _supabase "select tablename from pg_tables
  where schemaname = '_analytics' and tablename ~ '^log_events_[0-9a-f_]{36}\$' order by 1")
[ -n "$tables" ] || { echo "$ts FAIL: no log table found"; exit 1; }

total=0
for t in $tables; do
  while :; do
    lag=$(sql postgres "select coalesce(max(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)), 0)::bigint / 1048576
      from pg_replication_slots where database = 'postgres'")
    [ "$lag" -lt "$MAX_LAG_MB" ] || { echo "$ts FAIL: replication is $lag MB late, stopped"; exit 1; }
    n=$(sql _supabase "with gone as (
        delete from _analytics.$t where ctid = any(array(
          select ctid from _analytics.$t
          where timestamp < (now() at time zone 'utc') - interval '$KEEP_DAYS days' limit $BATCH))
        returning 1)
      select count(*) from gone")
    total=$((total + n))
    [ "$n" -eq "$BATCH" ] || break
    sleep 1
  done
done
echo "$ts ok deleted=$total tables=$(wc -w <<<"$tables") keep_days=$KEEP_DAYS"
