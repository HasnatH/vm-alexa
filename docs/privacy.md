# Privacy

VM Alexa is an unofficial app. It is not affiliated with Amazon or Voice Monkey.

The app does not send data to the VM Alexa maintainer. There is no shared VM Alexa server.

## What stays on this Mac

- The Voice Monkey API token, in the login Keychain
- The schedule server secret, in the login Keychain
- Routine nicknames, menu visibility, and display order
- Appearance, font size, menu bar, and notification settings
- The default sunrise and sunset place, if you set one

## What the app sends to Voice Monkey

When you add a token, the app calls the public Voice Monkey API at `https://api-v3.voicemonkey.io` to:

- list routine triggers
- trigger a routine you click or schedule

Those requests include your token. Voice Monkey's own privacy policy covers what Voice Monkey and Amazon do with that traffic.

## What the optional schedule Worker stores

Schedules run in a Cloudflare Worker that **you** deploy. The Worker stores:

- schedule times, repeat days, and routine names
- recent run results
- skipped and handled slots
- sunrise and sunset place name, latitude, and longitude, when you use those schedule types
- your Voice Monkey token and schedule secret, as Wrangler secrets

Each person should deploy their own Worker. Do not put someone else's token on a Worker you control for them unless they asked you to.

## Location

Location is used only to set sunrise and sunset for this Mac. The place you pick can be stored on a sunrise or sunset schedule in your Worker.
