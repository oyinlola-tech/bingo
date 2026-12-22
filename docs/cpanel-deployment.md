# Deploying Bingo on cPanel without shell access

Godot remains the game client. GitHub Actions builds the Node server and mail
job into self-contained bundles, uploads a versioned release through cPanel's
HTTPS File Manager API, switches the startup files and requests a Passenger
restart. No SSH, server-side npm install or interactive shell is required.
Supabase still provides Auth, PostgreSQL and Realtime.

## One-time hosting setup

1. In cPanel, add `bingo.oluwayemi.me` as a domain. In Cloudflare, create an
   A record `bingo` pointing to the shared IP shown in cPanel. Keep it DNS-only
   while issuing the certificate. The observed IP was `51.38.146.100`.
2. Use Let's Encrypt SSL in cPanel to install a certificate for the hostname.
   Confirm HTTPS works with a trusted certificate before sending credentials
   or changing the Supabase email hook. If using Cloudflare proxy later, set
   TLS to Full (strict).
3. In File Manager, create `/home/telente/bingo-app` and a private
   `/home/telente/.bingo.env` outside the web root. Set permissions to 0600.
   Copy the variable names from `backend/.env.example`, supply the production
   values privately, and set `APP_URL=https://bingo.oluwayemi.me`.
   Preserve the existing session, abuse and hook secrets when migrating.
   Configure SMTP with the mailbox's secure outgoing settings.
4. In Application Manager, register an application for
   `bingo.oluwayemi.me`, path `bingo-app`, startup `app.js`. The host must
   support Node 22 or newer and allow environment variables. Set
   `BINGO_ENV_FILE=/home/telente/.bingo.env`. If registration requires the
   startup file first, deploy the first release before registering.
5. In cPanel Manage API Tokens, create a dedicated deployment token. Treat it
   as a privileged account credential. Store it directly in GitHub, never in
   the repository or chat. Rotate it if exposed.

## GitHub Actions

Create the `cpanel-production` GitHub environment with these secrets.

| Secret | Value |
| --- | --- |
| `CPANEL_API_URL` | Trusted HTTPS cPanel origin, such as `https://cpanel.telente.site` |
| `CPANEL_USER` | cPanel account username |
| `CPANEL_TOKEN` | Dedicated cPanel API token |

Set repository variable `CPANEL_DEPLOY_ENABLED=true` when ready. Run
**Deploy to cPanel** manually in Actions. Subsequent pushes to main deploy
automatically. The workflow uploads only built application files. It does not
upload secrets or modify database contents. Old release directories remain
available for recovery; review disk usage periodically. To roll back, redeploy
the desired commit.

The cPanel API must permit File Manager uploads and creating directories.
If the provider disables API tokens, File Manager API access or Node apps,
ask the host to enable them. The workflow has not been verified against a
live cPanel token.

## Database and email

The separate **Verify and migrate** workflow applies pending Supabase migrations
using the `production` environment secrets documented in that workflow.
Review migrations before pushing to main. Never reset the production database.

After HTTPS and the application work, update Supabase Auth's site URL and
Send Email hook to `https://bingo.oluwayemi.me/api/send-auth-email`. Preserve
the signing secret. Add the hostname to the Turnstile widget. Check SMTP
SPF and DKIM in cPanel Email Deliverability and publish the required records
in the authoritative DNS zone. Test registration, verification, recovery,
multiplayer and rankings before retiring the existing deployment.

For mail retries and cleanup, use cPanel Cron Jobs with the host's Node 22
executable and `/home/telente/bingo-app/mail-cron.mjs`. Ask the provider for
the executable path if it is not shown in Application Manager.
