# Hosting Bingo on cPanel

Use the repository root as the Node.js application. Godot runs in the browser and
the Node process serves both the exported game and the API from the same origin.

## cPanel deployment

- Repository branch: the branch containing the Node hosting configuration
- Application path: leave blank (repository root)
- Runtime: Node.js 22 or newer
- Package manager: npm
- Build command: `npm run build`
- Startup command: `npm start`
- Build output directory, if requested: `bingo-server`
- Domain: `bingo.telente.site`

Choose Node.js application hosting. A static-only deployment cannot run the API.
The build bundles the backend and copies the existing Godot web export into
`bingo-server`. It does not rebuild Godot source. Re-export the Godot web build
when game scenes or scripts change before deploying.

Set the variables from `backend/.env.cpanel.example` in the app's private
environment. Set `APP_URL=https://bingo.telente.site` and
`BINGO_DATABASE_MODE=postgres`. The app also supports a private
`~/.bingo.env` file. Environment variables take precedence. Configure the
separate PostgreSQL settings (PGHOST, PGPORT, PGDATABASE, PGUSER, PGPASSWORD), SMTP credentials, session and abuse secrets, cron secret,
and Turnstile keys before starting. Remove DATABASE_URL when using the separate
settings. A DATABASE_URL remains supported as an alternative for managed hosts. Add the new hostname to the Turnstile widget.

The hosting platform must provide the `PORT` environment variable or support
Node's default port 3000. Startup applies the checked, additive SQL migrations
under a PostgreSQL advisory lock. Back up the database before the first deploy.
An existing untracked Bingo schema is deliberately rejected for manual review.
Do not expose the environment file or put secrets in Git.

Check `https://bingo.telente.site/api/challenge` for a JSON response and open
the homepage to verify the Godot game. If provisioning stalls, inspect the
deployment/build and runtime logs. A provisioning message alone does not
identify the failure.
