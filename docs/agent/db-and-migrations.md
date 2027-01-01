# DB And Migrations Notes

Updated: 2026-12-24

Read this for schema, SQL, RPC, RLS, and production DB work.

## Source Of Truth

- Main migration folder: `supabase/migrations/`.
- Legacy snapshot: `supabase.sql` can be useful for search, but migrations and live DB state win.
- Edge functions may depend on schema fallback behavior; inspect both SQL and function code before changing.

## Safe Migration Flow

1. Inspect current code path and live schema.
2. Prefer additive migrations: new columns, indexes, or functions with backwards compatibility.
3. Avoid destructive schema changes unless a backup and rollback are ready.
4. Apply migration first in local/staging when possible.
5. Run targeted tests.
6. Apply production migration with a timestamped SQL file.
7. Verify live tables/RPC behavior after deploy.

## Important Areas

- `register_device_token`: mobile FCM token registration.
- `notification_events`: in-app notifications and push delivery tracking.
- `post_order_event`: order/chat notification event creation.
- `orders`, `shipments`, `messages`, `conversations`: high-risk business tables.
- `categories`: labels are user-facing FR/AR data; preserve UTF-8 when applying SQL remotely. Use base64 or a
  file transfer, not a lossy shell paste from Windows.
- RLS policies: never bypass without a service role edge function reason.

## Orders: Client Write Rights (2026-12-24)

- Trigger `orders_00_guard_client_write` limits direct API updates: the buyer or driver may only change
  `shipping_selection`; the seller may change status, payment, carrier, tracking, label and fee columns.
- A new `orders` column that the app must write has to be added to these lists, or the write is refused.
- Orders are created through `create_order` only (no INSERT policy). Server jobs (service role) are not limited.

## Orders: Stock (2026-12-24)

- `create_order` takes one unit when the order is placed; delivery only counts
  the sale (`sold_count`).
- Trigger `orders_stock_on_cancel` gives the unit back on cancellation and takes
  it again if the order is reactivated. `orders.stock_released` records it.
- A delivered order never gives its unit back automatically. A listing hidden
  because its last unit went comes back online when that order is cancelled.
- App and edge functions must not adjust `stock_quantity` on order changes.
- Regression test, on a throwaway copy of the schema only:
  `psql -f supabase/tests/orders_stock_test.sql`.

## Listings: Sold Out And Restock (2026-12-24)

- Trigger `products_auto_archive` closes a listing at stock 0 (`sold`, archived).
- Restocking it reopens it (`active`, visible) for every client; the app sends
  the stock only.
- Restocking never un-archives a listing blocked by moderation, nor one the seller
  hid while it still had stock. One hidden by hand that then sells out reappears.
- Regression test, on a throwaway copy of the schema only:
  `psql -f supabase/tests/products_restock_test.sql`.

## Listings: Blocked By Moderation (2026-12-24)

- A blocked listing is always archived, whoever writes (trigger
  `products_keep_moderation`): seller edit, Restore, order cancellation, server.
- Restore does nothing on it, without an error: raising would also stop order
  cancellations. After the admin lifts the block, the seller restores it.
- Regression test, on a throwaway copy of the schema only:
  `psql -f supabase/tests/products_blocked_test.sql`.

## Account Deletion Request (2027-01-01)

- `submit_account_deletion_request` records the request, makes the profile private and
  removes push tokens. The admin processes it in the moderation screen.
- `profiles` has no `updated_at` column: a function writing it fails at run time, not at creation.
- Regression test, rolled back at the end, preferably on a throwaway copy:
  `psql -f supabase/tests/account_deletion_request_test.sql`.

## Function Privileges (mandatory for every new function)

- Supabase default privileges grant EXECUTE to `anon` and `authenticated`.
  `revoke ... from public` does NOT remove them: always write
  `revoke execute on function ... from public, anon, authenticated;` then grant
  only the roles that need it.
- A check like `if auth.uid() is not null and ... then raise` lets guests through.
  Test `auth.uid() is null` explicitly, or revoke `anon`.
- Edge functions calling server-only RPCs must use the service-role client
  without the caller's `Authorization` header.
- Regression test, on a throwaway copy of the schema only:
  `psql -v phase=2 -f supabase/tests/privileged_functions_test.sql`.

## Production Guardrails

- Do not paste secrets in SQL files.
- Do not run broad deletes without an explicit bounded predicate.
- For chat/order fixes, preserve idempotency and dedupe keys.
- For stock changes, confirm whether the flow is real order, arranged delivery, or chat-only.

