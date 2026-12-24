# Bingo on cPanel

Godot remains the client. The cPanel deployment uses Node 22+, PostgreSQL,
local account authentication, SMTP and PostgreSQL notifications. Supabase and
Vercel remain available during the transition. No SSH access is required.

## Hosting setup

1. In cPanel, create the PostgreSQL database and a dedicated database user using
   **PostgreSQL Database Wizard**. Grant that user access to the Bingo database
   only. Record the full names shown by cPanel.
2. In File Manager, create /home/telente/.bingo.env outside the web root.
   Copy the contents of backend/.env.cpanel.example into it and enter the
   database credentials, mailbox password and Turnstile keys privately.
   Set permissions to 0600. Enter PGHOST, PGPORT, PGDATABASE, PGUSER and
   PGPASSWORD separately. Use the full cPanel database and user names. Quote
   passwords containing # or spaces. Confirm host and port with the provider.
   Remove DATABASE_URL if using these fields.
3. The SMTP mailbox is bingo@telente.site. Use the secure outgoing settings
   from **Email Accounts → Connect Devices**. The observed settings were
   mail.telente.site, port 465, TLS. Check SPF and DKIM in Email Deliverability.
4. Generate the missing session and abuse secrets using the bundled
   bootstrap-secrets.mjs job. In **Cron Jobs**, use the host's Node 22 executable
   followed by /home/telente/bingo-app/bootstrap-secrets.mjs. Remove the job
   after it succeeds. Existing nonempty secrets are preserved. Do not rotate
   ABUSE_HASH_SECRET casually because it identifies existing accounts.
5. In **Application Manager**, register bingo.oluwayemi.me with application
   path bingo-app and startup file app.js. Node 22 or newer is required.
   The application must be able to read /home/telente/.bingo.env. The generated
   startup file sets BINGO_ENV_FILE automatically.
6. Add a recurring cron job using the same Node executable and
   /home/telente/bingo-app/mail-cron.mjs for queued emails and cleanup.
   Ask the host for the Node executable path if it is not shown in cPanel.

If Application Manager cannot start Node 22 or the account cannot install
pgcrypto, the hosting provider must enable those capabilities. If there is a
reverse proxy, ask the host for its exact trusted IPs and configure
TRUSTED_PROXY_IPS. Never trust arbitrary forwarded headers. Incorrect proxy
configuration makes network-based ranking protection unreliable.

## GitHub deployment

In the cpanel-production GitHub environment, set CPANEL_API_URL,
CPANEL_USER and CPANEL_TOKEN. Use a dedicated cPanel API token and protect it
as a privileged credential. Set repository variable CPANEL_DEPLOY_ENABLED=true.
**Deploy to cPanel** builds and uploads versioned releases over HTTPS without
SSH. It does not upload credentials or database contents. Keep old releases
until the new one is verified.

When BINGO_DATABASE_MODE=postgres, startup applies only pending SQL migrations.
A PostgreSQL advisory lock prevents concurrent migration runs. Applied
migrations are checksum-verified. An untracked existing Bingo schema is
refused. Never edit an applied migration. The database user must own the
Bingo schema. No reset or data deletion is performed.

The legacy Supabase migration workflow runs only if the repository variable
SUPABASE_MIGRATIONS_ENABLED is explicitly true.

## Existing accounts and games

A fresh database starts empty. To preserve existing Supabase accounts and
history, back up both databases and schedule a maintenance window. Stop writes
to the old application before the final import. Keep the old deployment and
database available for rollback.

1. Obtain a read-only Supabase PostgreSQL connection suitable for a consistent
   snapshot. It must be able to read auth.users and the Bingo tables. Use a
   secure direct or session connection. Store it temporarily as
   SOURCE_DATABASE_URL in the private .bingo.env file.
2. Run /home/telente/bingo-app/import-supabase.mjs through cPanel Cron Jobs
   with the Node 22 executable. Without --apply it only reports row counts.
   Review those counts and confirm the destination is empty.
3. Run the same command with --apply once. The importer locks the destination,
   imports accounts and game data transactionally, and refuses a populated
   destination. It supports Supabase bcrypt password hashes. Unsupported
   accounts cause the import to stop for review. Existing sessions and
   one-time codes are deliberately not imported. Users sign in again.
4. Remove the import cron job and SOURCE_DATABASE_URL immediately. Verify
   account counts, sign-in, profiles, leaderboard and a two-player match.
   Keep backups until the cutover is verified.

The import preserves game history, statistics, trust and security records.
Trust fingerprints are recalculated with the destination abuse key. Temporary
sessions, rate-limit buckets, pending mail and recovery grants are not copied.
An interrupted import rolls back account and game rows. The schema migrations
may already have been applied, which is safe to retry on the empty target.

## Security and cutover

Turnstile is validated server-side using TURNSTILE_SECRET_KEY and the expected
hostname. Add bingo.oluwayemi.me to the widget. Passwords use scrypt, imported
bcrypt hashes remain supported, and sessions are revocable, encrypted,
HttpOnly and Secure. Email codes expire after ten minutes and are single-use.
SMTP credentials and database URLs stay on the server.

The client receives authorized room snapshots through long polling awakened
by PostgreSQL LISTEN/NOTIFY. Notifications contain only room IDs. A timeout
restores state after disconnection. The database validates moves and results.

Do not switch the public game or disable Supabase until real SMTP delivery,
Turnstile, imported login, reconnection and ranking have been tested on cPanel.

## Registration diagnostics

Passenger writes redacted JSON lines to
`~/bingo-private-logs/application.jsonl` outside the web root. The file rotates
at 5 MiB to `application.jsonl.previous`. If writing fails, records fall back
to the Passenger stderr log. No passwords, email addresses, codes or session
tokens are included in these structured records.

The server checks SMTP authentication on startup without sending a message.
Use the **Deploy to cPanel** workflow with **read_diagnostics** enabled to
read the last 50 redacted records. A registration failure includes a request
reference and a stage such as `account_insert`, `code_store` or
`email_transport`. Check the private log in cPanel File Manager for older
records. SMTP configuration errors require updating the private environment
file and restarting Passenger. The generated `~/.bingo-passenger.env` is the
file currently loaded by Passenger.

### DNS outage and SMTP

The hosting provider's DNS resolver may fail for the mail hostname. SMTP
resolves it locally first, then uses DNS over HTTPS. For the known cPanel mail
endpoint only, a last-resort address is used while delegation is unavailable.
TLS still verifies the configured mail hostname. Review the fallback address
if the hosting server changes. Restore the authoritative nameservers at the
registrar to remove this dependency and restore public DNS for the site.
