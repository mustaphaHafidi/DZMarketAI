# Access Rules

Updated: 2027-01-01

Read this before adding a table, a policy, a file bucket, or a screen that reads another user's data.

## Rules In Place

- `couriers`: read-only for the app (`anon`, `authenticated`). Changes go through a migration or the service role.
- `products`: a listing with `moderation_status` `masked` or `blocked` is returned only to its owner, a superadmin,
  the parties of an order on it, and a buyer the owner already answered in chat
  (`can_read_moderated_product`). Any other read returns no row, not an error: keep `maybeSingle()` in the app.
- Opening a conversation does not grant access: anyone can open one on any listing id.
- Bucket `messages`: listed by the file owner only. Public links work in every public bucket.
- Buckets `products`, `avatars`, `messages`: 20 MB, jpeg, png, webp, gif, heic, heif. `labels`: 10 MB.
  A new upload type needs a migration on `storage.buckets` first, or the upload fails with 415.
- `profiles` has no `lang`, `preferences` or `updated_at`. One unknown column makes the API refuse the whole row.

## Every New Table

- Supabase grants full rights to `anon` and `authenticated` by default: enable RLS, or revoke the writes.
- The last check of the test below fails if a table is left writable without RLS.

## Test

`psql -U supabase_admin -f supabase/tests/access_rules_test.sql` (28 checks, rolled back at the end, 0.1 s).

## API Errors In The Database Log

- Since 2027-01-01 the role `authenticator` logs its SQL errors: `docker logs supabase-db 2>&1 | grep ERROR`.
  Detail lines are off on purpose (they hold row values); the statement shows parameters as `$1`.
- The rest of the database stays at `log_min_messages=fatal`, set on the container command line, so
  `ALTER SYSTEM` has no effect on it. Use `ALTER ROLE ... SET` instead.
