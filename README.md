# VM Alexa

VM Alexa is a macOS Dock and MenuBar app for [Voice Monkey](https://voicemonkey.io) routine triggers for Amazon Alexa. The main window is the full app: Home, Routines, Schedules, History, and Settings. The menu bar extra is optional and stays available for quick triggers.

This is an unofficial app. It is not affiliated with Amazon or Voice Monkey.

A successful click or scheduled run shows `Sent to Alexa`. That result means Voice Monkey handed the trigger to Alexa and Alexa accepted it. It does not mean the plug has finished its routine. A routine that turns a plug on, waits, then turns it off keeps running inside Alexa after this app has already shown success.

The repository name is `vm-alexa`. The installed app is `VM Alexa.app`. The bundle identifier is `local.vmalexa.app`.

## Use the app

If you only want to run VM Alexa, download the unsigned app from GitHub Releases. You do not need Xcode for this. The Mac needs macOS 14 or later.

1. Open the [latest release](https://github.com/HasnatH/vm-alexa/releases/latest).
2. Download `VM-Alexa.app.zip`.
3. Unzip it and copy `VM Alexa.app` into `/Applications` or `~/Applications`.
4. The first time you open the unsigned app, right-click `VM Alexa.app` in Finder and choose **Open**. If macOS still blocks it, open **System Settings > Privacy & Security** and choose **Open Anyway**.
5. Create an API token at [app.voicemonkey.io/tokens](https://app.voicemonkey.io/tokens).
6. Open VM Alexa, choose Settings or press Command-Comma, open Account, paste the token, and save.

The token is stored in your login Keychain. It is not written into the app or the repository.

Each Voice Monkey account has a monthly request quota. Free accounts currently get 200 requests. Listing routines and triggering them both count. Check [Voice Monkey pricing](https://voicemonkey.io/pricing) for the current limits.

Schedules need a Cloudflare Worker as well as the Mac app. Open Settings > Account and choose **Setup schedule server**. The app installs the Worker tools, asks you to finish Cloudflare login if needed, asks you to enter and confirm a secret, then saves the Worker address and secret. You still need Node.js and a Cloudflare account.

You can also run the same setup from the repository root:

```bash
./setup-schedule-server.sh
```

If you already deployed the Worker yourself, paste the address and secret into the Account fields. Until both values are saved, manual clicks still work. Worker details are in [docs/scheduler.md](docs/scheduler.md).

## Build from source

Use this if you want to change the code.

- macOS 14 or later
- Xcode or the Xcode Command Line Tools

```bash
git clone https://github.com/HasnatH/vm-alexa.git
cd vm-alexa
./scripts/build-app.sh
open ~/Applications/VM\ Alexa.app
```

The build script installs `~/Applications/VM Alexa.app`.

Closing the main window hides it. The app keeps running, the Dock icon stays, and schedules keep syncing. Click the Dock icon to open Home again. Command-Q, VM Alexa > Quit, and Quit at the bottom of the menu bar panel quit the whole app.

## Home, Routines, Schedules, History, and Settings

Home shows the next run, routine triggers, upcoming runs, and recent history. Hidden routines still appear here and can still be triggered.

Routines lists every routine trigger. You can give each routine a nickname, drag routines to reorder them, and turn off Show in menu to hide a routine from the menu. A hidden routine can still be triggered from Home and Routines, and can still be scheduled. The Routines tab is the only place that shows the original Voice Monkey name when a nickname is set.

Schedules is the Clock-style list. Add, edit, turn On or Off, skip, and delete schedules there. History is its own sidebar item, with All, Routine, and Dates filters.

Settings lives in the Dock window. Location stores the default place and timezone for sunrise and sunset. Appearance can follow System, Light, or Dark, and Font size can be Small, Regular, or Large. The default appearance is System. The default font size is Regular. Disclaimer says the app is unofficial and is not affiliated with Amazon or Voice Monkey.

## Menu bar

Settings > Menu Bar can hide the menu bar extra and hide the Upcoming section. The Dock icon remains the way back into the app. The menu panel keeps the system appearance and adds Open VM Alexa.

## Schedules

Schedules are stored and run by a Cloudflare Worker in the `scheduler` folder, so they still fire while the Mac is asleep. Use **Setup schedule server** in Settings > Account, or run `./setup-schedule-server.sh` from the repository root.

If you set the Worker up yourself, open Settings > Account and enter:

- Your Worker URL in **Schedule server address**, for example `https://voice-monkey-scheduler.<your-subdomain>.workers.dev`
- The schedule secret in **Schedule server secret**. This is the same value you set as the Worker's `SCHEDULE_SECRET`.

Then choose Save schedule server. The schedule secret is stored in your login Keychain. Reset schedule server asks for confirmation, then removes both the saved address and secret from this Mac. Until both values are saved, the menu and manual clicks still work.

A schedule can fire at a clock time, sunrise, or sunset. Sunrise and sunset stay unavailable until Settings > Location has a picked place and timezone.

If the app cannot reach the Worker, it shows `Could not reach the schedule server`. If the Worker rejects the saved secret, it shows `The schedule server rejected the secret`.

The Worker keeps its own copy of the Voice Monkey token. Saving a new token in the app updates only this Mac. Run **Setup schedule server** again, or run `./setup-schedule-server.sh`, to copy the current token to the Worker.

## Notifications

When a scheduled run finishes, VM Alexa can post a notification. Settings > Notifications shows the macOS permission state. If permission has not been decided, Allow Notifications asks macOS. If permission is denied, the pane says `Notifications are off in System Settings` and Open System Settings opens the macOS Notifications settings. If permission is allowed, Enable notifications turns VM Alexa notifications on or off. The default is on. Manual clicks do not post a notification.

## Tests

```bash
swift test
cd scheduler && npm install && npm test
```

## Fonts and icons

The app bundles Plus Jakarta Sans and IBM Plex Sans under the SIL Open Font License. The license files live next to the font files in `Sources/VoiceMonkeyMenu/Resources/Fonts/`. Icons come from [Phosphor](https://github.com/phosphor-icons/swift), which is MIT licensed. See [NOTICE](NOTICE).

## Privacy

The app talks to Voice Monkey and, if you configure schedules, to a Cloudflare Worker that you deploy. It does not send data to the VM Alexa maintainer. Details are in [docs/privacy.md](docs/privacy.md).

## Secrets

Do not commit:

- Voice Monkey API tokens
- The schedule server secret
- `scheduler/.dev.vars`
- `scheduler/wrangler.jsonc`
- Cloudflare login state under `scheduler/.wrangler/`

Those values belong in the login Keychain or in Wrangler secrets.

## License

MIT. See [LICENSE](LICENSE).

This is an unofficial app. It is not affiliated with Amazon or Voice Monkey.
