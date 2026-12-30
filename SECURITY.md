# Security

VM Alexa is an unofficial client for the public Voice Monkey API. It is not affiliated with Amazon or Voice Monkey.

## Reporting a vulnerability

Please use GitHub private vulnerability reporting on this repository. Do not open a public issue for a suspected leak or other security problem.

If private reporting is unavailable, contact the maintainer through the GitHub account that owns this repository.

## Secrets

Never commit or paste:

- Voice Monkey API tokens
- The schedule server secret
- `scheduler/.dev.vars`
- Cloudflare login state under `scheduler/.wrangler/`

The Mac app stores the Voice Monkey token and the schedule server secret in the login Keychain. The Worker stores `VOICEMONKEY_TOKEN` and `SCHEDULE_SECRET` as Wrangler secrets.

If a token or secret is exposed, revoke or rotate it immediately:

1. Delete the Voice Monkey token at [app.voicemonkey.io/tokens](https://app.voicemonkey.io/tokens) and create a new one.
2. Save the new token in VM Alexa.
3. Update the Worker with `npx wrangler secret put VOICEMONKEY_TOKEN`.
4. If the schedule secret leaked, set a new `SCHEDULE_SECRET` and save the same value in the app.
