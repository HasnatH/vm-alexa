# Contributing

Thanks for helping with VM Alexa. This is an unofficial app and is not affiliated with Amazon or Voice Monkey.

## Before you start

- Read the [README](README.md) for setup.
- Read [SECURITY.md](SECURITY.md) before reporting a vulnerability.
- Do not include tokens, schedule secrets, or personal Worker URLs in issues or pull requests.

## Development

- macOS 14 or later
- Xcode or the Xcode Command Line Tools
- Node.js, for the scheduler tests

```bash
swift test
cd scheduler && npm install && npm test
```

## Pull requests

1. Keep each change focused.
2. Add or update tests for Core behavior.
3. Describe what changed and how you checked it.
4. Do not commit `dist/`, `.build/`, `scheduler/node_modules/`, `scheduler/wrangler.jsonc`, or secrets.

By contributing, you agree that your work is licensed under the MIT License.

## Publishing a release

Do not commit `VM Alexa.app`. Put the unsigned app on GitHub Releases instead.

1. Build and install the app locally.
2. Zip the app:

```bash
ditto -c -k --keepParent "$HOME/Applications/VM Alexa.app" VM-Alexa.app.zip
```

3. Create the release and upload the zip:

```bash
gh release create v1.0.0 VM-Alexa.app.zip --title "VM Alexa 1.0.0" --notes "Download VM-Alexa.app.zip. The first time you open the unsigned app, right-click VM Alexa.app in Finder and choose Open. If macOS still blocks it, open System Settings > Privacy & Security and choose Open Anyway."
```

4. Confirm the release page shows the zip, and that the README install steps still match.
