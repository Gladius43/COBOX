# Security and privacy

COBOX runs locally as the signed-in macOS user. It is an unsandboxed, locally built app. Inspect the Swift sources, build scripts and optional shortcut generator before you run them.

## What crosses each boundary

| Component | What it receives | Controls and limits |
| --- | --- | --- |
| Divoom TimeBox | Pixel colors or a native clock or temperature command | The app looks for an already paired TimeBox-audio. It checks packet length and checksum, bounds the input buffer, reads acknowledgments and backs off after disconnects. It automatically tries the unique paired TimeBox, or the connected one if multiple speakers match. Bluetooth names alone cannot verify physical identity. |
| Codex CLI | A request for account limits via standard input and output | COBOX runs an executable from a short list of fixed paths. It uses the CLI’s existing session. It does not read credential files, submit a prompt, enumerate threads or expose a listening socket. The CLI can contact OpenAI using its normal configuration. |
| Apple Shortcuts | The name COBOX Weather after you opt in | The supplied shortcut fetches a forecast at Kyiv’s public city centre. Check the actions before import. Anyone who can edit that shortcut locally can change what runs. Turn weather off before renaming or replacing it. |
| macOS Core Audio | Device metadata and system defaults for input, sound and alerts | Two independent switches are on by default. Input protection restores the internal Mac microphone after any change to the system input. It never opens a recording stream or saves a microphone selection. Output protection remembers non-TimeBox output identifiers locally and restores an available alternative if macOS selects TimeBox. |
| macOS accessory power data | TimeBox battery level | COBOX reads the local `pmset -g accps -xml` snapshot, filters the connected TimeBox entry, and ignores unrelated accessories. It validates the reported battery level and shows it in the menu. |
| Local storage | Mode, focus timer deadline, brightness, latest drawing, pause state and weather preference | Forecast text is read from a temporary private directory, then the directory is removed. The reader accepts a regular file up to 64 KiB and rejects invalid timestamps, units and malformed values. COBOX stores aggregate counters and the last reading for the current weekly window. Clear them under Pace. No weather history is retained. |

### Optional desktop status and task reports

* On a fresh install, chat status is disabled. If enabled, COBOX opens local databases under `~/.codex` using SQLite read-only mode with symbolic links disabled. It uses `sqlite/codex.db` for active thread identifiers, `state_5.sqlite` for eligibility and optional display names, and `thread_history_1.sqlite` for run IDs, times and status. The adapter does not query message bodies, previews or transcripts. Pinning a chat stores its thread identifier in local app preferences until you choose **Unpin**. Run identifiers and optional chat names stay in memory. In **Status and names** mode, COBOX looks up the pinned chat’s name even between tasks. A chat name can itself be sensitive.
* The question alert runs a narrow SQL filter on recent `logs_2.sqlite` technical records. SQLite checks for the two input-tool markers and returns thread IDs and timestamps. Raw log text is never displayed, copied to preferences or forwarded. These schemas can change. Turning off local chats stops polling and clears in-memory chat data. The saved pin remains available when tracking resumes. You can unpin while tracking is off.
* Scripts write small JSON files under `~/Library/Application Support/COBOX/Tasks`, a private directory for the current user. Labels and progress are local plaintext. Choose generic task names. COBOX checks ownership, type, size, identifier and ranges. The app removes completed reports after 30 seconds and abandoned reports after a day while it is running. Other processes under the same account can supply reports. No report can trigger a shell command or a user approval.
* Event sounds use generated PCM and a dedicated Core Audio queue with the TimeBox output UID verified before playback. The existing output guard is independent. Automatic cues are suppressed during quiet hours, sleep and pause.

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
