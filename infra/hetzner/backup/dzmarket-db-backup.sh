#!/usr/bin/env bash
# Daily DZMarket backup, installed on the app server as /usr/local/bin/dzmarket-db-backup.
#   database  -> local (7 days) + private bucket on the storage server (30 days)
#   user files -> mirrored from the storage server to the app server
# Credentials are read from the Supabase .env and never printed.
set -euo pipefail
umask 077
cd /opt/supabase/docker
DIR=/opt/supabase/backups/daily
FILES=/opt/supabase/backups/files
BUCKET=dzm-db-backups
MC_IMAGE=quay.io/minio/mc:latest # Docker Hub "minio/mc" is no longer available
mkdir -p "$DIR" "$FILES"
env_value() { grep -m1 "^$1=" .env | cut -d= -f2- | tr -d '"\r'; }
export MC_HOST_bk="http://$(env_value MINIO_ACCESS_KEY):$(env_value MINIO_SECRET_KEY)@$(env_value MINIO_ENDPOINT)"
mc() { docker run --rm --network host -e MC_HOST_bk -v "$DIR:/dump:ro" -v "$FILES:/files" "$MC_IMAGE" "$@"; }

ts=$(date +%Y%m%d-%H%M%S)
docker exec supabase-db pg_dump -U supabase_admin -d postgres -Fc </dev/null > "$DIR/postgres-$ts.dump.tmp"
mv "$DIR/postgres-$ts.dump.tmp" "$DIR/postgres-$ts.dump"
docker exec supabase-db pg_dumpall -U supabase_admin --globals-only </dev/null | gzip > "$DIR/globals-$ts.sql.gz"

tables=$(docker exec -i supabase-db pg_restore -l < "$DIR/postgres-$ts.dump" | grep -c ' TABLE DATA ')
[ "$tables" -ge 40 ] || { echo "$ts FAIL: only $tables tables in the dump"; exit 1; }

mc mb --ignore-existing "bk/$BUCKET" >/dev/null
mc cp --quiet "/dump/postgres-$ts.dump" "/dump/globals-$ts.sql.gz" "bk/$BUCKET/" >/dev/null

# Mirror every other bucket (never --remove: a deleted file stays in the copy).
for b in $(mc ls bk | awk '{print $NF}' | tr -d '/'); do
  [ "$b" = "$BUCKET" ] || mc mirror --quiet --overwrite "bk/$b" "/files/$b" >/dev/null
done

find "$DIR" -type f -mtime +7 -delete
mc rm --recursive --force --older-than 30d "bk/$BUCKET" >/dev/null 2>&1 || true
echo "$ts ok tables=$tables dump=$(stat -c %s "$DIR/postgres-$ts.dump") files=$(find "$FILES" -type f | wc -l)"
