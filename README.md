# Bingo Grid Duel

The Pillowfort Godot 4.5 game remains the client. Its original scenes, art, audio, animations and pass-and-play mode are retained. Online Duel adds accounts, private rooms, server-validated play, profiles, history and rankings. The exported WebGL 2.0 client lives in `backend/public`. The archived `server/` directory is not needed in production.

## Architecture

- Godot 4.5.2 uses the Compatibility renderer and a single-threaded web export. GDScript calls same-origin Vercel functions with HTTPRequest and subscribes to Supabase Realtime. Periodic snapshots recover missed events and suspended browser tabs.
- Vercel runs stateless API handlers in `backend/api`. Supabase Auth handles password hashing and email verification. PostgreSQL owns room membership, boards, moves, results and statistics. Room mutations lock the room and validate turns and revisions. Results are processed once in the same transaction.
- The browser receives an encrypted, Secure, HttpOnly, SameSite=Lax session cookie. A separate revocable database session expires after 12 hours or 30 minutes idle, with at most three active sessions per account. Supabase access tokens are provided to the client for read-only, RLS-protected Realtime subscriptions.
- A signed Supabase Send Email hook delivers Auth mail through the Vercel API and Resend. React Email templates provide branded verification, reset, welcome and security messages. A database outbox retries failed application mail.

## Security and ranking

The API checks origins, validates input, rate-limits requests in PostgreSQL and requires Cloudflare Turnstile for registration, login and password reset. Auth endpoints also need Turnstile enabled in Supabase to prevent direct bypass. The API rejects known disposable domains and domains without a usable MX record, recording keyed email fingerprints and rejection reasons without storing raw rejected addresses. Gmail and common Outlook aliases share an identity. Confirmed email is required for application access. DNS failures fail closed and may temporarily reject legitimate mail.

Ranked matches require two approved accounts verified at least 24 hours earlier, distinct observed networks, at least 12 calls and a normal finish. A pair can earn one ranked result per rolling 24 hours and each player at most five ranked results per rolling 24 hours. Other completed matches remain in history as casual and do not change rankings. Disconnects and matches with a network change cannot earn ranked wins. These rules also apply to rematches. Leaderboards prioritize wins, then win rate and best streak.

Network and email signals are HMAC fingerprints. Network evidence is cleared after 48 hours for inactive rooms; rejected-email signals expire after 30 days. Shared households and carrier networks may be classified as casual. Separate networks and real email addresses can still evade detection. Review security events and investigate suspicious activity; no application can guarantee prevention of every attack or identify every alternate account.

Administrators can block or review an account in `account_trust`. Changing status immediately denies application sessions and ranked actions. Revoke its sessions by setting `revoked_at` on matching `app_sessions`. Restrict access to these tables to trusted operators. Review `security_events` and `abuse_signals` through the Supabase SQL editor. Avoid exporting identifiers unnecessarily.

## One-time Supabase and Resend setup

1. Create a Supabase project. Apply migrations using the GitHub workflow below or run `supabase link --project-ref YOUR_PROJECT_REF` and `supabase db push` from `backend/`. Migrations are versioned and only pending files run. Back up existing data first. Do not use `db reset` against production. If an existing database has manually created objects, reconcile its migration history and schema before the first push. The security migration adds columns and tables and preserves existing results.
2. In Auth, enable email confirmation and secure password changes, disable anonymous sign-ins, set minimum password length to 12, and enable leaked-password protection if available. Set the Site URL to the exact HTTPS origin and allow it as a redirect. Set OTP expiry to 3600 seconds and access-token lifetime to 15 minutes. Configure provider Auth rate limits and enable password-change security notifications. The app limits passwords to 72 UTF-8 bytes for bcrypt.
3. Create a Cloudflare Turnstile widget for the production hostname. Enable CAPTCHA protection with provider Turnstile and its secret in Supabase Auth. Set the public site key as `TURNSTILE_SITE_KEY` in Vercel. Do not put the Turnstile secret in the client. Configure a separate widget or hostname for local testing.
4. Verify your sending domain in Resend. Publish the SPF and DKIM records Resend supplies, and configure DMARC for the domain. Create a sending-scoped Resend API key and set RESEND_API_KEY and EMAIL_FROM in Vercel. Disable email link tracking.
5. Configure the Supabase Send Email hook as an HTTPS hook pointing to `APP_URL/api/send-auth-email`. Generate a signing secret in the format `v1,whsec_<base64 32 random bytes>` and set the same value as SEND_EMAIL_HOOK_SECRET in Vercel. Deploy Vercel before enabling the hook. Set the Site URL to the production HTTPS origin. The hook sends signup and recovery codes through Resend for entry in Godot. No custom SMTP or paid template editing is needed. Set the template asset URL to your deployed origin when regenerating.
6. Verify the `game_rooms` table is in the `supabase_realtime` publication. The migration adds it and enables RLS. Keep the service-role key private.

## GitHub migrations and Vercel

Connect this repository to Vercel. Set Root Directory to `backend`, framework preset to Other and Node.js to 22 or newer. Add every variable in `backend/.env.example` to the Vercel production environment. Generate independent 32-byte secrets with `openssl rand -base64 32` for SESSION_SECRET and ABUSE_HASH_SECRET, and `openssl rand -hex 32` for CRON_SECRET. Keep the abuse key stable or existing fingerprints will no longer match. Use the canonical HTTPS origin for APP_URL.

In GitHub, create the `production` environment and set these Actions secrets

- `SUPABASE_ACCESS_TOKEN`
- `SUPABASE_DB_PASSWORD`
- `SUPABASE_PROJECT_REF`

The workflow tests pull requests and pushes, then applies pending migrations on main after tests pass. It serializes production migrations and never resets the database. Configure environment protection as appropriate. Vercel builds automatically from GitHub. Enable a Vercel deployment check for the migration job if available so production traffic waits for migration success. Keep schema changes backward compatible because independent deployments can overlap. Run the workflow manually for the first migration before directing traffic to the application.

The protected Vercel cron runs daily to retry mail and prune security records. Use a more frequent trusted scheduler if faster retries are required. Monitor failed outbox records, provider logs and security events. Configure Vercel firewall rate limits for abusive traffic and enable available managed protections. Preview environments need separate Supabase, Turnstile and URL configuration.

## Local development

Copy `backend/.env.example` to `backend/.env.local` and fill the values. Never commit secrets. Configure Supabase redirects and Turnstile for localhost. Run

```bash
cd backend
npm ci
npm run dev
```

Open http://localhost:3000 in a browser with WebGL 2.0. Use HTTPS for production. The Godot native client is intended for development and does not support the browser security challenge.

## Export and verification

Install Godot 4.5.2 and its Web export templates. After changing Godot sources, run

```bash
GODOT=/path/to/godot ./deploy/export-web.sh
```

Commit the export and `deploy/web-source.sha256` together. CI checks source freshness. The web export does not require cross-origin isolation.

Run `cd backend && npm test` for API unit tests. CI applies migrations to disposable PostgreSQL and runs `backend/tests/game.sql`, `reconnect.sql` and `abuse.sql`. Set BINGO_TEST_DATABASE_URL to a disposable migrated database to enable the concurrent-move test. Run `godot --headless --path . res://tests/client_test.tscn` for client state tests. The SQL bootstrap is only for local testing and must never be applied to Supabase.

Local verification included a fresh PostgreSQL migration, game and abuse tests, concurrent moves, Godot headless tests, an exported Chromium WebGL mobile sign-in view at 390×844, and npm audit. Screenshots are in `docs/verification/`. Live Supabase, Turnstile, Resend, Vercel deployment and physical-device testing require your credentials and configuration. Test two independent accounts, email delivery and rendering in Gmail, Outlook and Apple Mail before launch.
