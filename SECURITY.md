# Security and privacy

COBOX runs locally as the signed-in macOS user. It is an unsandboxed, locally built app. Inspect the Swift sources, build scripts and optional shortcut generator before you run them.

## What crosses each boundary

| Component | What it receives | Controls and limits |
| --- | --- | --- |
| Divoom TimeBox | Pixel colors or a native clock or temperature command | The app looks for an already paired TimeBox-audio. It checks packet length and checksum, bounds the input buffer, reads acknowledgments and backs off after disconnects. It automatically tries the unique paired TimeBox, or the connected one if multiple speakers match. Bluetooth names alone cannot verify physical identity. |
| Codex CLI | A request for account limits via standard input and output | COBOX runs an executable from a short list of fixed paths. It uses the CLI’s existing session. It does not read credential files, submit a prompt, enumerate threads or expose a listening socket. The CLI can contact OpenAI using its normal configuration. |
| Apple Shortcuts | The name COBOX Weather after you opt in | The supplied shortcut fetches a forecast at Kyiv’s public city centre. Check the actions before import. Anyone who can edit that shortcut locally can change what runs. Turn weather off before renaming or replacing it. |
| macOS Core Audio | Default sound and system alert output identifiers | The display-only switch remembers non-TimeBox output identifiers locally. It restores a usable non-TimeBox output only when the current default selects the TimeBox. Disabling the switch restores normal macOS audio routing. |
| macOS accessory power data | TimeBox charge and reported power state | COBOX reads the local `pmset -g accps -xml` snapshot, filters the connected TimeBox entry, and ignores unrelated accessories. It treats missing charge-state data as unknown. |
| Local storage | Mode, focus timer deadline, brightness, latest drawing, pause state and weather preference | Forecast text is read from a temporary private directory, then the directory is removed. The reader accepts a regular file up to 64 KiB and rejects invalid timestamps, units and malformed values. The application does not store a history of usage or weather readings. |

Login at sign-in is an opt-in registration of the app itself through macOS ServiceManagement. Users can disable it in COBOX or System Settings. The app does not request Screen Recording, Accessibility, microphone or email permissions. It does not need a phone, an API key pasted into the app or a cloud relay. Apple and Codex services have their own data policies. Selecting the optional **anyone** signing mode sends the shortcut to Apple for inspection. See [Apple’s signing instructions](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac).

## Local checks

Use a clean checkout. Run these commands before sharing changes.

```sh
swift package show-dependencies
swift test -Xswiftc -warnings-as-errors
./script/build_and_run.sh --build
codesign --verify --strict --verbose=2 dist/COBOX.app
git diff --check
```

For secret scanning, use [Gitleaks](https://github.com/gitleaks/gitleaks) against the files to be shared. Keep local app bundles, device photos, signed shortcuts, user defaults, private logs and raw account output out of commits. An ad hoc signature checks local bundle integrity. It does not establish a developer identity or Apple notarization.

For a security concern, use GitHub’s private reporting option if available. Avoid posting credentials, device addresses or personal logs in public issues.
