#!/usr/bin/env bash
# Daily DZMarket backup, installed on the app server as /usr/local/bin/dzmarket-db-backup.
#   database  -> local (7 days) + private bucket on the storage server (30 days)
#   user files -> copied from the storage server to the app server (nothing is ever removed)
# "check" mode (second cron line): no successful backup for 26 h -> one row in the admin error list.
# Only the DZMarket storage bucket is read. Credentials come from the Supabase .env and are never printed.
set -euo pipefail
umask 077
cd /opt/supabase/docker
DIR=/opt/supabase/backups/daily
FILES=/opt/supabase/backups/files
BUCKET=dzm-db-backups
ts=$(date +%Y%m%d-%H%M%S)
trap 'rc=$?; rm -f "$DIR/postgres-$ts.dump.tmp"; [ $rc -eq 0 ] || echo "$ts FAIL: exit $rc"' EXIT
mkdir -p "$DIR" "$FILES"

# The marker is written only at the very end of a full run, so it also covers a run
# that never started or was killed.
if [ "${1:-}" = check ]; then
  if [ -z "$(find "$DIR" -name last-success -mmin -1560)" ]; then
    docker exec supabase-db psql -U supabase_admin -d postgres -qv ON_ERROR_STOP=1 -c \
      "insert into public.app_errors(platform, message, context) values ('server',
       'Sauvegarde DZMarket : aucune sauvegarde réussie depuis 26 h',
       jsonb_build_object('code', 'db_backup_missing', 'log', '/var/log/dzmarket-db-backup.log'))"
    echo "$ts ALERT: no successful backup for 26 h"
  fi
  exit 0
fi

env_value() { grep -m1 "^$1=" .env | cut -d= -f2- | tr -d '"\r'; }
export RCLONE_CONFIG=/dev/null RCLONE_CONFIG_BK_TYPE=s3 RCLONE_CONFIG_BK_PROVIDER=Minio
export RCLONE_CONFIG_BK_ACCESS_KEY_ID="$(env_value MINIO_ACCESS_KEY)"
export RCLONE_CONFIG_BK_SECRET_ACCESS_KEY="$(env_value MINIO_SECRET_KEY)"
export RCLONE_CONFIG_BK_ENDPOINT="http://$(env_value MINIO_ENDPOINT)"
files_bucket=$(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' supabase-storage </dev/null |
  grep -m1 '^GLOBAL_S3_BUCKET=' | cut -d= -f2-)
[ -n "$files_bucket" ] || { echo "$ts FAIL: storage bucket name not found"; exit 1; }

docker exec supabase-db pg_dump -U supabase_admin -d postgres -Fc </dev/null > "$DIR/postgres-$ts.dump.tmp"
mv "$DIR/postgres-$ts.dump.tmp" "$DIR/postgres-$ts.dump"
docker exec supabase-db pg_dumpall -U supabase_admin --globals-only </dev/null | gzip > "$DIR/globals-$ts.sql.gz"

tables=$(docker exec -i supabase-db pg_restore -l < "$DIR/postgres-$ts.dump" | grep -c ' TABLE DATA ')
[ "$tables" -ge 40 ] || { echo "$ts FAIL: only $tables tables in the dump"; exit 1; }

rclone mkdir "bk:$BUCKET"
rclone copy "$DIR" "bk:$BUCKET" --include "*-$ts.*"
rclone check "$DIR" "bk:$BUCKET" --include "*-$ts.*" --one-way --quiet

rclone copy "bk:$files_bucket" "$FILES/$files_bucket" --quiet

find "$DIR" -type f -mtime +7 -delete
rclone delete "bk:$BUCKET" --min-age 30d --include "postgres-*.dump" --include "globals-*.sql.gz"
touch "$DIR/last-success"
echo "$ts ok tables=$tables dump=$(stat -c %s "$DIR/postgres-$ts.dump") files=$(find "$FILES" -type f | wc -l)"
