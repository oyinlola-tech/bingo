# cPanel Application Manager deployment

The GitHub Actions workflow **Deploy to cPanel** supports an explicit
**Deploy Bingo using cPanel Application Manager** dispatch option. This
publishes the bundled Node server and Godot web export to
`bingo.telente.site` through Passenger, without a container.

The `cpanel-production` environment needs `CPANEL_API_URL`,
`CPANEL_USER`, and `CPANEL_TOKEN` secrets. Set the repository variable
`CPANEL_DEPLOY_ENABLED` to `true` only when deployment is intended.
Choose only the Passenger deployment option for this target.

The cPanel account needs Application Manager, Node.js 22 or later,
PostgreSQL access to `telente_bingo`, and permission to create the
subdomain if it does not already exist. The startup script reads the
private `~/.bingo.env` and creates `~/.bingo-passenger.env` once with
owner-only permissions. Keep this file outside the web root and back
it up securely. Edit the Passenger file to change runtime settings and
restart the application afterward. Never commit either file.

Migrations run at startup under a PostgreSQL advisory lock. Applied
migrations are checksum-verified and existing untracked Bingo schemas
require manual review. The deployment does not drop tables or delete
old releases. Configure public DNS and a valid TLS certificate for
the subdomain in cPanel if they are not already available.

## PostgreSQL 10 compatibility

For PostgreSQL versions before 13, the migration runner adapts the standalone
SQL in memory. It installs restricted helper functions and supplies random
UUIDs from Node's operating-system cryptographic RNG. No existing migration
files are rewritten. Invitation codes retain their original 48-bit entropy.
The compatibility tests run against a disposable PostgreSQL 10 instance.

PostgreSQL 10 is end-of-life and no longer receives upstream security fixes.
Use the newest supported server version when the hosting provider can
provide one. Application controls cannot compensate for an unpatched server.
