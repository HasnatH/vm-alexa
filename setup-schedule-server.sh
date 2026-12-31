#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SCHEDULER_DIR="${VM_ALEXA_SCHEDULER_DIR:-$ROOT/scheduler}"
DATABASE_NAME="voice-monkey-schedules"
PLACEHOLDER_ID="REPLACE_WITH_YOUR_D1_DATABASE_ID"

say() {
  printf '%s\n' "$1"
}

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1
}

add_node_paths() {
  local extra=(
    /opt/homebrew/bin
    /usr/local/bin
    "$HOME/.nvm/current/bin"
  )
  local dir
  for dir in "${extra[@]}"; do
    if [[ -d "$dir" ]]; then
      PATH="$dir:$PATH"
    fi
  done
  if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
    # nvm is a shell function; load it so GUI-launched setups can find Node.
    # shellcheck disable=SC1091
    . "$HOME/.nvm/nvm.sh"
  fi
  if [[ -d "$HOME/.nvm/versions/node" ]]; then
    local latest
    latest="$(ls -1d "$HOME/.nvm/versions/node"/v* 2>/dev/null | sort -V | tail -n 1 || true)"
    if [[ -n "$latest" && -d "$latest/bin" ]]; then
      PATH="$latest/bin:$PATH"
    fi
  fi
  export PATH
}

json_field() {
  node -e '
    const fs = require("fs");
    const input = fs.readFileSync(0, "utf8");
    const data = JSON.parse(input);
    const path = process.argv[1].split(".");
    let value = data;
    for (const key of path) value = value?.[key];
    if (value === undefined || value === null) process.exit(2);
    process.stdout.write(String(value));
  ' "$1"
}

database_id_from_list() {
  node -e '
    const fs = require("fs");
    const name = process.argv[1];
    const rows = JSON.parse(fs.readFileSync(0, "utf8"));
    const match = Array.isArray(rows) ? rows.find((row) => row && row.name === name) : null;
    if (!match || !match.uuid) process.exit(2);
    process.stdout.write(String(match.uuid));
  ' "$DATABASE_NAME"
}

worker_url_from_output() {
  node -e '
    const fs = require("fs");
    const text = fs.readFileSync(0, "utf8");
    const matches = text.match(/https:\/\/[A-Za-z0-9.-]+\.workers\.dev/g) || [];
    const preferred = [...matches].reverse().find((url) => url.includes("voice-monkey-scheduler"));
    const url = preferred || matches[matches.length - 1];
    if (!url) process.exit(2);
    process.stdout.write(url);
  '
}

ensure_wrangler_config() {
  local config="$SCHEDULER_DIR/wrangler.jsonc"
  local example="$SCHEDULER_DIR/wrangler.jsonc.example"
  if [[ -f "$config" ]]; then
    return
  fi
  if [[ ! -f "$example" ]]; then
    fail "Could not find wrangler.jsonc.example"
  fi
  cp "$example" "$config"
}

patch_database_id() {
  local config="$SCHEDULER_DIR/wrangler.jsonc"
  local database_id="$1"
  node -e '
    const fs = require("fs");
    const file = process.argv[1];
    const databaseID = process.argv[2];
    const text = fs.readFileSync(file, "utf8");
    const next = text.replace(/"database_id"\s*:\s*"[^"]*"/, `"database_id": "${databaseID}"`);
    if (next === text && !text.includes(`"database_id": "${databaseID}"`)) {
      process.stderr.write("Could not write the database id into wrangler.jsonc\n");
      process.exit(1);
    }
    fs.writeFileSync(file, next);
  ' "$config" "$database_id"
}

prompt_hidden() {
  local label="$1"
  local value=""
  if [[ ! -t 0 ]]; then
    fail "$label is required"
  fi
  printf '%s' "$label"
  IFS= read -r -s value
  printf '\n'
  printf '%s' "$value"
}

confirm_secret() {
  local secret="${VM_ALEXA_SCHEDULE_SECRET:-}"
  local confirm=""
  if [[ -z "$secret" ]]; then
    if [[ "${VM_ALEXA_NONINTERACTIVE:-}" == "1" ]]; then
      fail "Enter a schedule server secret"
    fi
    secret="$(prompt_hidden "Enter secret: ")"
    confirm="$(prompt_hidden "Confirm secret: ")"
    if [[ "$secret" != "$confirm" ]]; then
      fail "The secrets do not match"
    fi
  fi
  secret="$(printf '%s' "$secret" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  if [[ -z "$secret" ]]; then
    fail "Enter a schedule server secret"
  fi
  SCHEDULE_SECRET="$secret"
}

voice_monkey_token() {
  local token="${VM_ALEXA_VOICEMONKEY_TOKEN:-}"
  if [[ -z "$token" ]]; then
    if [[ "${VM_ALEXA_NONINTERACTIVE:-}" == "1" ]]; then
      fail "Save a Voice Monkey token first"
    fi
    token="$(prompt_hidden "Enter Voice Monkey token: ")"
  fi
  token="$(printf '%s' "$token" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
  if [[ -z "$token" ]]; then
    fail "Save a Voice Monkey token first"
  fi
  VOICEMONKEY_TOKEN="$token"
}

logged_in() {
  local json
  json="$(npx wrangler whoami --json 2>/dev/null || true)"
  printf '%s' "$json" | json_field loggedIn 2>/dev/null | grep -qx true
}

ensure_login() {
  if logged_in; then
    say "Already signed in to Cloudflare."
    return
  fi
  if [[ "${VM_ALEXA_NONINTERACTIVE:-}" == "1" ]]; then
    say "NEED_LOGIN"
    say "Finish signing in to Cloudflare in the browser, then continue."
    exit 10
  fi
  say "Finish signing in to Cloudflare in the browser, then come back here."
  npx wrangler login
  if ! logged_in; then
    fail "Cloudflare login did not finish"
  fi
}

ensure_database() {
  local list id
  list="$(npx wrangler d1 list --json)"
  if id="$(printf '%s' "$list" | database_id_from_list)"; then
    say "Using the existing schedule database."
  else
    say "Creating the schedule database..."
    npx wrangler d1 create "$DATABASE_NAME"
    list="$(npx wrangler d1 list --json)"
    id="$(printf '%s' "$list" | database_id_from_list)" || fail "Could not create the schedule database"
  fi
  if [[ -z "$id" || "$id" == "$PLACEHOLDER_ID" ]]; then
    fail "Could not find the schedule database id"
  fi
  patch_database_id "$id"
}

apply_sql() {
  local file="$1"
  local output
  if output="$(npx wrangler d1 execute "$DATABASE_NAME" --remote --file="$file" 2>&1)"; then
    return
  fi
  if printf '%s' "$output" | grep -qiE 'duplicate column|already exists'; then
    return
  fi
  printf '%s\n' "$output" >&2
  fail "Could not apply $file"
}

write_secrets_file() {
  local file="$1"
  SCHEDULE_SECRET="$SCHEDULE_SECRET" VOICEMONKEY_TOKEN="$VOICEMONKEY_TOKEN" node -e '
    const fs = require("fs");
    fs.writeFileSync(process.argv[1], JSON.stringify({
      SCHEDULE_SECRET: process.env.SCHEDULE_SECRET,
      VOICEMONKEY_TOKEN: process.env.VOICEMONKEY_TOKEN,
    }));
  ' "$file"
  chmod 600 "$file"
}

check_schedule_server() {
  local url="$1"
  local attempt status=""
  for attempt in 1 2 3 4 5 6; do
    status="$(
      WORKER_URL="$url" SCHEDULE_SECRET="$SCHEDULE_SECRET" node -e '
        const url = process.env.WORKER_URL.replace(/\/$/, "") + "/v1/snapshot";
        fetch(url, {
          headers: {
            Authorization: "Bearer " + process.env.SCHEDULE_SECRET,
            "User-Agent": "VoiceMonkeyMenu/1.0",
          },
        }).then((res) => {
          process.stdout.write(String(res.status));
        }).catch(() => {
          process.stdout.write("0");
        });
      '
    )"
    if [[ "$status" == "200" ]]; then
      return
    fi
    sleep 2
  done
  if [[ "$status" == "401" ]]; then
    fail "The schedule server did not accept the secret"
  fi
  fail "Could not reach the schedule server"
}

add_node_paths

if [[ ! -d "$SCHEDULER_DIR" ]]; then
  fail "Could not find the scheduler folder"
fi
if ! need_cmd node || ! need_cmd npm || ! need_cmd npx; then
  fail "Install Node.js from https://nodejs.org, then try again."
fi

say "Setting up Schedule server..."
ensure_wrangler_config
cd "$SCHEDULER_DIR"

confirm_secret
voice_monkey_token

say "Installing Worker tools..."
if ! npm install; then
  fail "Could not install the Worker tools"
fi

say "Checking Cloudflare login..."
ensure_login

say "Checking the schedule database..."
ensure_database

say "Applying the schedule database schema..."
apply_sql "./schema.sql"
if [[ -f "./migrations/0001_add_enabled_at.sql" ]]; then
  apply_sql "./migrations/0001_add_enabled_at.sql"
fi
if [[ -f "./migrations/0002_add_sun_fields.sql" ]]; then
  apply_sql "./migrations/0002_add_sun_fields.sql"
fi

say "Saving Worker secrets..."
SECRETS_FILE="$(mktemp)"
trap 'rm -f "$SECRETS_FILE"' EXIT
write_secrets_file "$SECRETS_FILE"

say "Deploying the schedule server..."
DEPLOY_OUTPUT="$(npx wrangler deploy --secrets-file "$SECRETS_FILE")"
rm -f "$SECRETS_FILE"
WORKER_URL="$(printf '%s' "$DEPLOY_OUTPUT" | worker_url_from_output)" || fail "Could not read the schedule server address from the deploy output"

say "Checking the schedule server..."
check_schedule_server "$WORKER_URL"

say "WORKER_URL=$WORKER_URL"
say "Schedule server created!"
say "Schedule server address: $WORKER_URL"
if [[ "${VM_ALEXA_NONINTERACTIVE:-}" != "1" ]]; then
  say "If you are not using the Dock app setup, paste that address and the same secret into Settings > Account."
fi
