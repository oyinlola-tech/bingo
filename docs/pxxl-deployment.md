# Deploy Bingo on Pxxl

Create a Node.js service from the GitHub repository, using branch `main`
and the repository root. Godot's existing web export is served by Node
alongside the API. Use Node 22 or newer, `npm run build` to build and
`npm start` to run. The service must run the start command. Do not choose
static-only hosting. The application listens on the platform's PORT.

Create a PostgreSQL database in the same Pxxl workspace and region. Prefer
a private database and link it to the service. In the service's Secrets,
select the database's DATABASE_URL reference. Pxxl documents the syntax
`${{postgres.DATABASE_URL}}` when the database is named postgres. Use the
actual name shown in your workspace. Alternatively paste the connection URL
into the secret field. Remove PGHOST, PGPORT, PGDATABASE, PGUSER and PGPASSWORD
if previously configured.

Set the remaining values from `backend/.env.pxxl.example`. Generate independent
32-byte base64 values for SESSION_SECRET and ABUSE_HASH_SECRET, and a random
CRON_SECRET. Configure Turnstile for bingo.telente.site. SMTP must be reachable
from Pxxl; verify the mailbox settings and test delivery. PostgreSQL migrations
run at startup under an advisory lock. The database account needs migration
permissions. Back up existing data before connecting it.

Attach bingo.telente.site in Pxxl's domain settings and follow its DNS
instructions. Verify HTTPS, the game, registration, email and a two-player match
before retiring any old deployment. Configure a scheduled authenticated GET to
/api/mail-worker with Authorization: Bearer <CRON_SECRET> for queued mail and
cleanup. Keep this secret out of public logs.

Pxxl variable references are described at
https://pxxl.app/changelog/variable-references
