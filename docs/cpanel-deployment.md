# Deploying Bingo on cPanel

This deployment hosts the Godot web export and Node API together on
`https://bingo.oluwayemi.me`. It currently uses the existing Supabase Auth,
PostgreSQL and Realtime services. Moving those services requires a separate
data and authentication migration. Keep the existing deployment available
until the new host passes verification.

## Hosting

1. Add `bingo.oluwayemi.me` in cPanel Domains. Confirm the hosting plan permits
   this domain. The account currently shows one addon domain slot and none used.
2. In Cloudflare DNS for `oluwayemi.me`, add an A record named `bingo` pointing
   to the IP supplied by cPanel. The observed shared IP was `51.38.146.100`;
   confirm it with the host first. Start with DNS only and obtain a valid
   certificate for the hostname. If proxying later, use Full (strict) TLS.
3. Use Application Manager to register the production application on that
   domain with path `bingo-app` relative to the home directory. The startup
   file is `app.js`. Confirm Node 22 or newer is available. The account also
   exposes Setup Node.js App if that is the provider's preferred interface.
4. Put configuration in a private file such as
   `/home/telente/.bingo.env`, readable only by the account (mode 600).
   Set `BINGO_ENV_FILE` to that path in the application environment. Copy
   variable names from `backend/.env.example`, retaining the existing
   Supabase, session, abuse and hook secrets securely. Set
   `APP_URL=https://bingo.oluwayemi.me`.
5. Create a dedicated mailbox under `telente.site` in Email Accounts. In its
   Connect Devices settings, copy the secure outgoing server and port.
   Set `SMTP_HOST`, `SMTP_PORT` (465 or 587), `SMTP_USER`,
   `SMTP_PASSWORD` and `EMAIL_FROM` to the mailbox address. Check SPF and
   DKIM in Email Deliverability and publish the host's records in the
   authoritative DNS zone. Never commit mailbox credentials.
6. After HTTPS and the API work, add the new hostname to the Turnstile widget
   and update Supabase Auth's site URL and Send Email hook URL to
   `https://bingo.oluwayemi.me/api/send-auth-email`. Keep the same signing
   secret. Test signup, verification, password reset, room play and
   leaderboard before retiring the old deployment.
7. Add a cPanel cron job for mail retries and security cleanup using the
   account's Node 22 executable, for example
   `BINGO_ENV_FILE=/home/telente/.bingo.env /path/to/node /home/telente/bingo-app/scripts/mail-cron.js`.
   Obtain the actual Node path from the hosting provider.

## GitHub deployment

The repository also includes cPanel Git deployment tasks in `.cpanel.yml`.
The GitHub repository is public and can be cloned without a GitHub token
to `/home/telente/bingo-repo`. After shell access and Node 22 are enabled,
configure `BINGO_ENV_FILE` in Application Manager and create a cPanel cron job
running `/bin/bash /home/telente/bingo-repo/deploy/cpanel-update.sh`.
The script pulls only fast-forward changes, builds a release and restarts
Passenger. The first deployment requires the private environment file.
Keep the application path set to `bingo-app`.

The current cPanel account reports shell access is disabled for Git clone
progress. Ask the hosting administrator to enable it if the clone remains
stalled. Cloudflare currently reports 205 of 200 DNS records in use.
Free a record slot by reviewing unused records or changing the plan before
adding the dedicated `bingo` record. Do not change the shared wildcard.

The `Deploy to cPanel` workflow runs tests and copies `backend/` over SSH,
installs production dependencies and signals Passenger to restart. It is
disabled until configured. In GitHub, create the `cpanel-production`
environment and add these secrets.

* `CPANEL_SSH_HOST` and `CPANEL_SSH_USER` for the hosting account.
* `CPANEL_SSH_PRIVATE_KEY` for a dedicated deployment key authorized on
  that account.
* `CPANEL_SSH_KNOWN_HOSTS` containing the server's verified SSH host key.

Set repository variable `CPANEL_SSH_PORT` if the port differs from 22.
Set `CPANEL_DEPLOY_ENABLED=true` after the application and SSH access are
configured. Run the workflow manually once and inspect the result. The
workflow does not upload environment files or run database migrations.
Restrict deployment keys and environment access. If SSH, rsync or Node 22
is unavailable, ask the host to enable it before enabling deployment.
