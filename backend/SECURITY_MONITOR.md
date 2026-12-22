# Mes Budgets Security Monitor

## Architecture and coverage

The Express API collects security metadata in `securityMonitor` and authentication flows. The detector classifies known app clients and known crawler user agents, flags request patterns that resemble injection or path traversal, classifies API responses, and identifies repeated financial mutations. It records metadata in PostgreSQL tables created by migration `059_security_monitor.sql`; a database trigger rejects updates to existing event records. Passwords, request bodies, authorization headers, session cookies, account identifiers used in failed login attempts, and financial amounts are not stored in these event records. A keyed HMAC fingerprint is used to count account targets without retaining their submitted identifier.

High severity events are committed together with their Telegram outbox rows. A worker sends them asynchronously, with a database lease, bounded exponential retries, and safe error codes. Telegram availability does not gate API availability or event persistence. The super admin console exposes security metrics, event filters, active IP blocks, delivery health, and manual unblock. Admin actions require the existing admin session, CSRF protection, and fresh TOTP verification.

## Active protection behavior

- The existing authentication limiter allows at most 30 requests per IP in 15 minutes.
- Failed login events are counted in the database. From the third failure for the same IP and account fingerprint in 15 minutes, the login path adds a progressive delay capped at 6 seconds.
- A temporary 15-minute IP block is attempted after at least 10 failures in 5 minutes only when there is corroborating evidence: at least five distinct account fingerprints or an unverified automation user agent. Known mobile clients and known search crawlers are not considered suspicious solely because they are automated.
- A block is recorded as `blocked` only after a read-back verifies the active database row. If verification or storage fails, the event is `protection_failed`; the system never claims containment. Less corroborated bursts are recorded as mitigated by the rate limiter and per-account delay.
- Active blocks apply to API requests in the current process. Other instances refresh the shared block list within 15 seconds; login requests also check PostgreSQL directly. Expired blocks stop applying automatically. Telegram `/unblock` requires a second confirmation command within five minutes; console unblock requires recent TOTP.
- The monitor records financial reads, writes, deletes, cross-account denials represented by HTTP 403, and repeated bulk deletion/budget mutation patterns. A normal single budget change is informational. It does not infer an attack solely from an ordinary change.

This is measurable, heuristic coverage, not a guarantee to identify all attacks. User-Agent can be forged, IP addresses may be shared or rotate, network-level request counters are per process, and a sufficiently distributed attack can evade per-IP thresholds. The current project has no CAPTCHA provider or adaptive challenge integration; rate limits, delayed authentication, authorization checks, and short temporary blocks are the implemented controls. Geo-location is not inferred from untrusted client headers. Configure trusted proxy behavior for the hosting topology before relying on source IP attribution.

## Telegram setup

1. Create a dedicated bot with BotFather. Keep the bot token private and use a bot separate from business notification flows.
2. Start a private conversation with the bot and obtain the numeric Telegram chat ID from a trusted Telegram update. Put only administrator private chat IDs in `SECURITY_TELEGRAM_ADMIN_CHAT_IDS`, comma-separated.
3. Set these variables in the backend hosting environment:
   - `SECURITY_TELEGRAM_BOT_TOKEN`
   - `SECURITY_TELEGRAM_ADMIN_CHAT_IDS`
   - `SECURITY_TELEGRAM_WEBHOOK_SECRET` (at least 32 characters; generate a fresh random value)
4. Configure Telegram's webhook to `https://<api-host>/admin/telegram/webhook`, passing the same secret as Telegram's `secret_token` parameter. Do this through Telegram's `setWebhook` API from a secure operator environment; do not put the bot token or secret into source control, tickets, or logs.
5. Restart/redeploy the backend and verify the worker/webhook status in the admin Security screen. The worker is `not_configured` until the dedicated token and at least one allowlisted chat ID are set. The webhook remains unavailable until its secret is configured.

The webhook accepts only updates with Telegram's secret header, validates a private allowlisted chat, and recognizes a fixed command list. Commands are `/start`, `/status`, `/security`, `/connections`, `/failed_logins`, `/threats`, `/blocked`, `/incidents`, `/unblock <IP>`, `/confirm_unblock <request-id>`, and `/help`. Unknown or free-form commands are ignored. No command executes code or accepts shell input.

## Configuration, migration, and delivery

The three dedicated environment variable names above are declared in `.env.example`, `.env.production.example`, and `render.yaml`; values remain operator-managed. Do not reuse the legacy `TELEGRAM_*` variables for this security bot. Apply the normal backend database migration process in development/staging first. Production migration execution is an operator deployment step; this implementation has not run it against a production database.

Build the admin app from `admin-web` with `npm run build`. The build copies Vite output into `backend/src/admin-ui`, the directory served by the API and included in its Docker image. The API server starts its durable alert worker and refreshes active blocks after database connectivity is established.

The outbox retries delivery up to 12 times with exponential backoff. Exhausted records remain persisted with `failed` status for operator review; automatic retry after exhaustion and an admin retry control are not currently implemented. Security events and outbox rows currently have no scheduled retention/archival policy. Establish a retention period and operational alert review before production use, consistent with applicable privacy requirements.

## Verification

Backend unit and integration tests exercise event redaction, severity classification, allowlisted Telegram commands, webhook authentication, admin-only access, false-positive behavior, and verified temporary blocks. The admin console has component tests for the dashboard and TOTP-gated unblock flow. No external attack simulation, production Telegram delivery, geo-IP service, CAPTCHA challenge, or distributed rate-limit load test is part of the automated suite.
