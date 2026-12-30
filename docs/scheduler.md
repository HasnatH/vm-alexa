# Schedule Worker

VM Alexa stores and runs schedules in a Cloudflare Worker so they still fire while the Mac is asleep. The Worker lives in `scheduler/`.

The Worker name in `scheduler/wrangler.jsonc` is `voice-monkey-scheduler`. That name is independent of the GitHub repository name `vm-alexa`.

## What you need

- A Cloudflare account
- Node.js
- Wrangler, installed from `scheduler/package.json`
- A D1 database
- Two Worker secrets: `SCHEDULE_SECRET` and `VOICEMONKEY_TOKEN`

`SCHEDULE_SECRET` is a password you choose. The Mac app sends it as `Authorization: Bearer <secret>`. `VOICEMONKEY_TOKEN` is the same kind of Voice Monkey API token the Mac app uses.

## First-time setup

From the repository root:

```bash
cd scheduler
npm install
npx wrangler login
npx wrangler d1 create voice-monkey-schedules
```

Copy the printed `database_id` into `scheduler/wrangler.jsonc`, replacing `REPLACE_WITH_YOUR_D1_DATABASE_ID`.

Apply the schema and later migrations:

```bash
npx wrangler d1 execute voice-monkey-schedules --remote --file=./schema.sql
npx wrangler d1 execute voice-monkey-schedules --remote --file=./migrations/0001_add_enabled_at.sql
npx wrangler d1 execute voice-monkey-schedules --remote --file=./migrations/0002_add_sun_fields.sql
```

`schema.sql` already includes the later columns for a new database. Run a migration only when that column is missing on an existing database.

Set the secrets. Wrangler prompts for each value. Do not put the values on the command line.

```bash
npx wrangler secret put SCHEDULE_SECRET
npx wrangler secret put VOICEMONKEY_TOKEN
```

Deploy:

```bash
npx wrangler deploy
```

Wrangler prints the Worker URL. Paste that URL and the same `SCHEDULE_SECRET` into VM Alexa under Settings > Account.

## Local Worker development

Copy `scheduler/.dev.vars.example` to `scheduler/.dev.vars` and fill in local values. `.dev.vars` is gitignored.

```bash
npx wrangler dev
```

## Tests

```bash
npm test
```

## Updating the Voice Monkey token

Saving a new token in the Mac app does not update the Worker. After you rotate the Voice Monkey token, run:

```bash
npx wrangler secret put VOICEMONKEY_TOKEN
```

## What the Worker stores

D1 keeps schedules, recent runs, skipped slots, and handled slots. It does not store the Mac Keychain. History in the app shows the latest runs returned by the Worker.

A clock schedule uses `kind` `clock`. Sunrise and sunset schedules also store the place name, latitude, and longitude used for that run.
