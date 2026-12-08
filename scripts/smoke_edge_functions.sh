#!/usr/bin/env bash
# Server-side smoke test of the edge functions with a throwaway account, deleted on exit.
# Run on the app server:  ssh root@<app> 'bash -s' < scripts/smoke_edge_functions.sh
# Prints HTTP codes only plus a short message; never prints keys or tokens.
set -uo pipefail
cd /opt/supabase/docker
ANON=$(grep '^ANON_KEY=' .env | cut -d= -f2-)
SR=$(grep '^SERVICE_ROLE_KEY=' .env | cut -d= -f2-)
API=http://127.0.0.1:8000
EMAIL="smoke-$(date +%s)@test.invalid"
PASS="Sm0ke-$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')"
field() { python3 -c "import sys,json;print(json.load(sys.stdin).get('$1',''))" 2>/dev/null; }

USER_ID=$(curl -s -m 20 "$API/auth/v1/admin/users" -H "apikey: $SR" -H "Authorization: Bearer $SR" \
  -H 'Content-Type: application/json' -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\",\"email_confirm\":true}" | field id)
[ -n "$USER_ID" ] || { echo "FAIL: test account not created"; exit 1; }
cleanup() {
  curl -s -o /dev/null -w "test account deleted: %{http_code}\n" -m 20 -X DELETE "$API/auth/v1/admin/users/$USER_ID" \
    -H "apikey: $SR" -H "Authorization: Bearer $SR"
}
trap cleanup EXIT
TOKEN=$(curl -s -m 20 "$API/auth/v1/token?grant_type=password" -H "apikey: $ANON" \
  -H 'Content-Type: application/json' -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}" | field access_token)
[ -n "$TOKEN" ] || { echo "FAIL: sign-in"; exit 1; }

call() { # name body
  local out code
  out=$(curl -s -m 40 -w '\n%{http_code}' "$API/functions/v1/$1" -H "apikey: $ANON" \
    -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d "$2")
  code=${out##*$'\n'}
  echo "$1 -> $code $(echo "${out%$'\n'*}" | tr -d '\n' | cut -c1-90 | sed "s/$USER_ID/<user>/g")"
}
call create_shipment '{"order_id":999999999}'
call courier-locations "{\"seller_id\":\"$USER_ID\",\"courier_id\":\"yalidine\",\"type\":\"wilayas\"}"
call estimate-shipping "{\"seller_id\":\"$USER_ID\",\"courier_id\":\"yalidine\"}"
call seller-delivery-settings "{\"ownerId\":\"$USER_ID\",\"courierId\":\"yalidine\"}"
call validate-courier '{"courierName":"yalidine","apiKey":"smoke","apiSecret":"smoke"}'

echo "rate limit counters written for the test account: $(docker exec supabase-db psql -U postgres -d postgres -At -c \
  "select count(*) from public.rate_limits where key like '%$USER_ID%'" </dev/null 2>&1 | tail -1)"
