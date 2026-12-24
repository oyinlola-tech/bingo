# Godot web frontend

Build with Godot 4.5.2 and its single-threaded Web export templates:

```bash
GODOT=godot bash deploy/build-vercel-frontend.sh /absolute/path/to/empty-output
```

Deploy only the output directory to Vercel. The API rewrite forwards requests
to `https://telente.site/bingo-api`. Configure the Passenger application on cPanel and set
`APP_URL=https://bingo.oluwayemi.me` in the private backend environment.
The browser uses the frontend origin for API calls and session cookies.
The cPanel domain must have a valid HTTPS certificate before enabling the rewrite.
