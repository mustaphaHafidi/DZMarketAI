# Admin, COD, Couriers and Conversations

Updated: 2026-12-10

Short durable summary of the 2026-09-08 read-only audit. The full report is kept
outside this repository. Open work: see [next-release-follow-ups.md](next-release-follow-ups.md).

## Cash on Delivery

- The live order flow is cash on delivery.
- `createMockPaymentIntent` in `lib/src/services/payment_service.dart` always
  throws: no order can be marked paid by the old mock flow.
- Move orders through server-side statuses. Never accept proof of cash collection
  from the client.
- A future payment provider needs a signed webhook, idempotency, and money kept
  separate from delivery cash.

## Couriers

- Ecotrack: the seller form accepts an HTTPS URL per company. Server functions use
  known Ecotrack hosts or hosts listed in `ECOTRACK_ALLOWED_HOSTS`.
- Ecotrack hosts and tenants can differ by company: get the official host from the
  provider before concluding that a token is invalid.
- Keep the Yalidine normalisation of a reversed credential pair.
- One account per seller and per courier in the current data model.
- Never return courier tokens to the client. No silent fallback to another host.

## Conversations and Offers

- Cancelled, empty or invalid offers exit before any chat room is created.
- Contact and valid-offer flows send a first message before opening the room
  (best effort).
- Do not delete existing empty rooms automatically.

## Admin and Jobs

- Superadmins keep full business access.
- The job runner is a server cron running every minute. Do not add a second
  scheduler without idempotency: it would duplicate jobs.
