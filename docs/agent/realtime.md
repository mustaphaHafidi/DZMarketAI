# Live Updates (Realtime)

Updated: 2027-01-02

Read this before adding a live table, or when a message does not appear by itself.

## Current State

- Publication `supabase_realtime` holds `messages`, `conversations` and `reads`, for inserts and updates only
  (migration `20270101150000`, active in production since 2027-01-01, no app release needed).
- It was empty before: every `.stream()` loaded once, then the server refused the subscription. The app hides
  that error (`realtimeNoise` in `lib/src/services/app_error_service.dart`), so nobody saw it.
- Realtime applies the table read rules to each subscriber. Measured delay: 0.1 to 0.2 s.
- Realtime rereads the publication by itself: no restart after a change.

## Rules

- Do not add `notification_events` yet. Up to 1.0.13, `notification_service.dart` shows one phone alert per
  live row, and the push shows another one. Remove that duplicate in the app first, then wait until most
  phones have the new version.
- Deletes are not published, because read rules do not apply to them. The app hides rows instead of deleting
  them. Before adding a table whose rows are deleted (`favorites`, `addresses`), review this choice.
- A screen that writes to a table it also listens to can loop. Check this in every installed version before
  adding a table. The chat room writes `reads` and does not listen to it.
- `orders`, `offers`, `favorites`, `addresses`, `driver_positions` still load once: same refusal as before.

## Lost Connection

- Each loss reaches `.stream()` as an error: a `StreamBuilder` then drops its data. If the reload after the
  reconnection fails, the stream ends for good. Wrap a live list with `keepLiveStream`
  (`lib/src/utils/keep_live_stream.dart`); the three chat lists already use it.
- A direct `.listen()` on a live stream needs `onError`, otherwise Crashlytics counts one "crash" per loss.
- `RealtimeSubscribeException` in Crashlytics is not an app exit: count the events per session first.
- Phone test over USB: `adb shell svc wifi disable` and `svc data disable`, then send from the other account.
  Measured after the network returns: a missed message shows in 19 to 30 s, Wi-Fi reconnection included.

## Test And Rollback

- `supabase/tests/realtime_chat_test.sql`, role `supabase_admin`, rolled back at the end, about 1 s on production:
  each row reaches its participants only, guests get nothing, and the test proves that it can detect a leak.
  Real connected users are counted too, so judge a recipient by identity, not against the simulated list.
- Rollback: `supabase/rollback/20270101150000_realtime_chat_tables_rollback.sql`, rehearsed in production.
  Copies on the server: `/opt/supabase/backups/sql-20270101-realtime-chat/`.
