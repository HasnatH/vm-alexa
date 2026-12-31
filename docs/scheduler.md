# Schedule Worker

VM Alexa stores and runs schedules in a Cloudflare Worker so they still fire while the Mac is asleep. The Worker lives in `scheduler/`.

The Worker name in `scheduler/wrangler.jsonc.example` is `voice-monkey-scheduler`. That name is independent of the GitHub repository name `vm-alexa`. Copy the example to `scheduler/wrangler.jsonc` before a manual Wrangler command. Setup does that copy for you. `scheduler/wrangler.jsonc` is local and gitignored.

## What you need

- A Cloudflare account
- Node.js
- Wrangler, installed from `scheduler/package.json`
- A D1 database
- Two Worker secrets: `SCHEDULE_SECRET` and `VOICEMONKEY_TOKEN`

`SCHEDULE_SECRET` is a password you choose. The Mac app sends it as `Authorization: Bearer <secret>`. `VOICEMONKEY_TOKEN` is the same kind of Voice Monkey API token the Mac app uses.

## Automatic setup

From VM Alexa, open Settings > Account and choose **Setup schedule server**.

From the repository root:

```bash
./setup-schedule-server.sh
```

The script is safe to run again. It copies `scheduler/wrangler.jsonc.example` to `scheduler/wrangler.jsonc` when the local file is missing, reuses an existing `voice-monkey-schedules` database, writes that database id into the local `scheduler/wrangler.jsonc`, applies the schema, deploys the Worker with the schedule secret and Voice Monkey token, checks that the Worker accepts the schedule secret, and prints the Worker URL. The Dock app setup saves that URL for you.

If you run the script yourself, paste the printed address and the same secret into Settings > Account. The Dock app setup saves those values for you.

Do not commit `scheduler/wrangler.jsonc`. It can contain your real `database_id`.

## Manual setup

From the repository root:

```bash
cd scheduler
npm install
npx wrangler login
npx wrangler d1 create voice-monkey-schedules
```

Copy `scheduler/wrangler.jsonc.example` to `scheduler/wrangler.jsonc`, then copy the printed `database_id` into `scheduler/wrangler.jsonc`, replacing `REPLACE_WITH_YOUR_D1_DATABASE_ID`.

Apply the schema and later migrations:

```bash
npx wrangler d1 execute voice-monkey-schedules --remote --file=./schema.sql
npx wrangler d1 execute voice-monkey-schedules --remote --file=./migrations/0001_add_enabled_at.sql
npx wrangler d1 execute voice-monkey-schedules --remote --file=./migrations/0002_add_sun_fields.sql
```

`schema.sql` already includes the later columns for a new database. Run a migration only when that column is missing on an existing database.

Deploy the Worker with its secrets in the same step, so the live Worker uses the new values. Put the secrets in a local JSON file that is not committed, then delete the file after the deploy.

```bash
npx wrangler deploy --secrets-file ./secrets.json
```

Wrangler prints the Worker URL. Paste that URL and the same `SCHEDULE_SECRET` into VM Alexa under Settings > Account.

## Local Worker development

Copy `scheduler/wrangler.jsonc.example` to `scheduler/wrangler.jsonc` if the local file is missing. Copy `scheduler/.dev.vars.example` to `scheduler/.dev.vars` and fill in local values. `.dev.vars` and `wrangler.jsonc` are gitignored.

```bash
npx wrangler dev
```

## Tests

```bash
npm test
```

## Updating the Voice Monkey token

Saving a new token in the Mac app does not update the Worker. After you rotate the Voice Monkey token, run **Setup schedule server** again or run `./setup-schedule-server.sh`.

## What the Worker stores

D1 keeps schedules, recent runs, skipped slots, and handled slots. It does not store the Mac Keychain. History in the app shows the latest runs returned by the Worker.

A clock schedule uses `kind` `clock`. Sunrise and sunset schedules also store the place name, latitude, and longitude used for that run.
