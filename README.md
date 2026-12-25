# COBOX

<img src="docs/app-icon.png" width="120" align="right" alt="COBOX app icon, inspired by the original red TimeBox speaker">

**See your remaining weekly Codex allowance on the original Divoom TimeBox.** COBOX is a native macOS menu bar app for the 11 × 11 Bluetooth speaker. The Codex percentage is available in the menu while you switch the LEDs to a forecast, clock, room thermometer, focus timer or pixel drawing. The compact menu bar shows only the TimeBox connection icon. Open the menu for the reported battery level.

<p align="center"><img src="docs/led.png" width="656" alt="Three 11 by 11 frames showing 73 percent remaining, rain and 8 degrees Celsius, and a yellow smile"></p>

The original TimeBox has 121 LEDs. Two large digits leave room for two bars at the bottom. The first shows quota and the optional blue bar shows the time left until reset. When the allowance is full, all three digits of 100 fit. The bar is approximate. The number is the remaining percentage reported by Codex after subtracting usage.

## Compatibility

| Component | What to check |
| --- | --- |
| Speaker | Original Divoom TimeBox, model **Timebox**, FCC ID **A8ITIMEBOX**, paired as **TimeBox-audio**. The Mini and Evo are separate models and are untested here. |
| Mac | macOS 13 or later is the deployment target. Tested on Apple silicon with macOS 15 and Swift 6.2. Use a recent Xcode with the macOS SDK. |
| Codex | An installed, signed-in Codex CLI with access to account limits. COBOX checks the ChatGPT and Codex app bundles, then the usual Homebrew paths. |
| Weather | Optional. Apple Shortcuts supplies the forecast for the next full hour in Kyiv, Ukraine. Python 3 is only needed to generate the shortcut. |

COBOX uses SwiftUI, AppKit and IOBluetooth. The Swift package has no third-party dependencies. The app runs in the menu bar, with no Dock icon. The interface follows the preferred macOS language, with English and Ukrainian translations.

<p align="center"><img src="docs/menu-status.png" width="530" alt="TimeBox menu bar icons for connected, connecting, offline and paused states in light and dark appearance"></p>

The menu bar icon uses a small TimeBox silhouette with a lit matrix, three dots, a slash or pause bars to indicate the connection state. COBOX reads the accessory battery level reported by macOS and displays it inside the menu. If a valid level is unavailable, the menu indicates that the battery level is unknown.

## Build and run

1. Pair the speaker in **System Settings → Bluetooth**. Connect **TimeBox-audio**.
2. With Xcode selected and the Codex CLI signed in, run the following commands.

```sh
git clone https://github.com/Gladius43/COBOX.git
cd COBOX
swift test
./script/build_and_run.sh --verify
```

3. If macOS asks for Bluetooth access, allow it for COBOX. Click the TimeBox icon in the menu bar. Choose **Codex** for a continuous reading.
4. To keep the app, quit it from the menu and copy `dist/COBOX.app` to your Applications folder. Launch that copy. Keep only one instance running.

The build script creates a locally signed bundle. After copying the app to Applications, enable **Open at login** in the menu to start COBOX automatically when you sign in to macOS. If macOS requests approval, use **Open Login Items** to allow COBOX. The toggle uses Apple's [ServiceManagement API](https://developer.apple.com/documentation/servicemanagement/smappservice). Use `./script/build_and_run.sh --build` to build without launching. Quit any installed copy before using the project run script.

## Display modes

<p align="center">
  <img src="docs/menu.png" width="365" alt="English COBOX menu showing the accessory battery level, weekly quota, reset date, six display choices and forecast">
  <img src="docs/editor.png" width="365" alt="The COBOX pixel editor with preset designs and a color palette">
</p>

*These previews use the app’s own views with fictional readings. The LED strip shows rendered examples of the frames sent to the device.*

| Mode | What the speaker shows |
| --- | --- |
| Codex | Remaining weekly percentage. Teal above 25%, amber at 11–25%, red at 0–10%. A separate 5-hour control appears only when that window exists. |
| Cycle | 50 seconds of Codex and 10 seconds of weather each minute. With no fresh forecast the percentage stays on screen. |
| Weather | A weather symbol above the temperature in °C. For −10 °C and colder, the minus sign takes priority over the degree mark. |
| Clock | The built-in 24-hour clock. This switches the view without setting the device time. |
| Room temp. | The TimeBox’s own temperature sensor in °C. |
| Timer | Starts at 25 minutes. Choose 5, 15, 25 or 50 minutes to restart. The last minute counts down in seconds. A smile appears at the end, then the weekly quota returns. If restarted during the countdown, the app restores the saved deadline. |
| Draw | Draw or erase cells on an 11 × 11 canvas. Try a smile, heart, busy sign or warm light. The latest drawing is kept locally. |

COBOX remembers the selected mode, pause state, brightness and drawing across launches. Brightness affects custom frames. For native modes, hold the physical + or − button. Pausing output releases the Bluetooth channel and attempts to restore the clock. The menu can still refresh. Quitting stops updates.

## Coby and parallel tasks

<p align="center"><img src="docs/signals.png" width="668" alt="Coby working, a question, 68 percent task progress and a successful check"></p>

Open **Coby & events → Tasks**. The main view keeps your weekly allowance visible. With nothing pinned and a chat active, Coby can appear for four seconds each minute on the weekly page. Choose **Show Coby continuously** for an animated companion. Coby can wave in the morning, blink while working, look tired at 5% or less, react to a rainy forecast, and fall asleep after ten minutes without observed work.

<p align="center">
  <img src="docs/coby.png" width="345" alt="Coby task picker with fictional chat and script names">
  <img src="docs/events.png" width="345" alt="A question with display duration, sound tests and quiet hours">
</p>

1. **Local Codex chats** starts off on a fresh install. Choose **Status only** or **Status and names** to enable local desktop activity. Names are only displayed in the menu. Without a display name, the start time identifies the chat.
2. With nothing pinned, the menu shows the active chat count. The blue envelope signals the last observed reply in a group. A reply chimes only if it took at least one minute. A question flashes an amber question mark. A failed task shows a red cross. A disappearing or interrupted task never earns a success mark.
3. **Pin a chat or script** by clicking an active row. A chat stays pinned until you choose **Unpin**, including after a reply, cancellation, restart or change of display mode. COBOX follows the next task in that same thread automatically. A script pin still covers one run and shows purple digits when the script reports progress. The focus timer has priority.
4. Under **Events**, select each event to set its display, duration and sound. Chimes use a dedicated audio queue bound to a unique live Bluetooth TimeBox output. Missing or ambiguous devices are skipped. Start with **Test display** and **Test chime**. Default cue volume is 25%, with quiet hours from 22:00 to 08:00 in local time. Manual sound tests bypass quiet hours. Equal start and end hours silence automatic sounds all day.

Activity support is experimental and depends on local desktop metadata. COBOX samples approximately every two seconds. A brief chat, delayed database write or change in the desktop schema may cause a missed signal. Question detection recognizes calls to `request_user_input` and `request_user_input_async`. It cannot tell whether you have answered, detect every approval dialog or identify a question written as ordinary text. The time-limited indication is a notification, not a live lock on the display. See [security and privacy](SECURITY.md).

### Following one chat across tasks

<p align="center"><img src="docs/pinned-chat.png" width="345" alt="The pinned chat waiting for a new task while a different chat is active"></p>

Pinning a chat selects **Cycle**. While the selected chat works, Coby appears. Between tasks the display alternates between 50 seconds of weekly allowance and 10 seconds of weather. Without a fresh forecast the allowance remains visible. Other chats can keep running without triggering the robot, sounds or completion alerts. You can still choose a different display mode. Select **Cycle** to return to this behavior.

The pinned chat remains visible under **Coby & events → Tasks**, even while idle. Choose **Unpin** to follow a different chat or script. COBOX 2.0 only kept the current run in memory. Select your main chat once after upgrading to 2.1.

### Report real progress from a script

Use the executable inside your installed app. Give each run a short, non-sensitive label. The following example reports 68%. Select **Check spreadsheet** in the Tasks list before finishing the run.

```sh
cobox="$HOME/Applications/COBOX.app/Contents/MacOS/COBOX"
job="$("$cobox" task start "Check spreadsheet")"
"$cobox" task update "$job" 680 1000
```

Send one terminal event once the work has finished.

```sh
"$cobox" task finish "$job"
```

Other endings are `task review "$job" 3` for three rows needing attention, `task fail "$job"` for a failure or `task cancel "$job"` to stop silently. A review count above 99 displays an exclamation mark alone. The script supplies both counts. A 100% reading does not imply validation passed. Send a progress update at least every 15 minutes to stay visible. Unpinned scripts stay silent.

### Weekly pace

<p align="center"><img src="docs/pace.png" width="345" alt="Daily budget and weekly time bar using fictional values"></p>

**Coby & events → Pace** compares the weekly percentage with the fraction of the 168-hour window remaining. Each bar rounds down to whole LEDs and keeps one lit for a small positive value. A longer blue bar means usage has exceeded an even weekly share.

The daily budget divides remaining percentage points by days until reset, with a minimum denominator of one day. The trend needs one hour of observed intervals and at least two percentage points of usage. The estimate of active hours needs 30 minutes of local chat activity and two points spent in active intervals. Parallel chats share one clock. Both estimates extrapolate observed consumption, which may include other devices or different workloads. Gaps longer than 150 seconds are excluded. A new weekly window clears the counters. Use **Clear estimates** to start again.

## Automatic reconnection

Once the TimeBox is paired, COBOX attempts to open its serial Bluetooth connection at launch and after Mac wake. Bluetooth discovery runs in the background. Failed attempts back off by 15, 30 and 60 seconds. An idle display is confirmed again every minute, so a silent connection failure can be detected. A successful connection restores the chosen mode.

When the speaker remains unavailable for 12 seconds, a small dismissible guide appears. The same steps are available in the menu while TimeBox is offline. Use **Try again** to request an immediate attempt. For a fully powered-off speaker, turn it on first. COBOX releases the connection while display output is paused.

<p align="center"><img src="docs/connection.png" width="382" alt="Offline connection guide with power and Bluetooth troubleshooting steps and retry button"></p>

## Microphone and sound output

Both switches are on by default and work independently.

* **Always use the built-in microphone** restores the Mac’s internal microphone whenever the system input changes, including after Bluetooth reconnects and manual changes. Turn this off before choosing a USB or headset microphone as the system default. If COBOX cannot identify an available internal microphone, it leaves the input alone. Apps with their own microphone selection keep that setting. COBOX never records audio.
* **Keep Mac audio off TimeBox** restores your last available output for sound and alerts if macOS selects TimeBox. It falls back to the Mac’s built-in output when needed. Turn this off to use TimeBox as a speaker while keeping the Mac microphone.

Protection runs while COBOX is open and the Mac is awake, even when display updates are paused. COBOX checks the defaults at launch and wake, listens for Core Audio changes and checks again every few seconds. A brief switch can occur before COBOX restores the default.

## Apple Weather for Kyiv

Weather is off by default. Inspect [the shortcut generator](script/make_weather_shortcut.py) before use. The shortcut requests an hourly forecast at a fixed public city centre, with no need for your current location. It returns rows containing an ISO date, temperature and condition. Only enable a shortcut you trust.

```sh
python3 script/make_weather_shortcut.py
open "dist/COBOX Weather.shortcut"
```

If personal signing fails, Apple offers a second mode. **This sends a copy of the shortcut to Apple for validation.** Use it only if you agree.

```sh
python3 script/make_weather_shortcut.py --mode anyone
open "dist/COBOX Weather.shortcut"
```

Review the actions in Shortcuts and add it under the exact name **COBOX Weather**. Run it once, approve the weather request if prompted, then enable weather in COBOX. Select **Cycle**. At 12:34 the display uses the 13:00 hourly forecast. Compare it with the same city and time in Apple Weather. The current temperature may differ.

COBOX invokes [Apple’s Shortcuts CLI](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac) every 15 minutes and at the hour. It does not switch to a different weather provider. The icon is a simplified interpretation of the condition. A question mark means the description was not recognized. [Apple Weather sources](https://weatherkit.apple.com/legal-attribution.html).

## Data and troubleshooting

- **Quota**. COBOX uses [Codex App Server](https://learn.chatgpt.com/docs/app-server#6-rate-limits-chatgpt) over private standard input and output. It requests `account/rateLimits/read` automatically once a minute. It selects the Codex window lasting 10,080 minutes in either slot. A five-hour window lasts 300 minutes. No chat turn is created.
- **Dashes**. The expected window is missing, the returned reset time has passed, or a reading is stale. After three minutes without a successful quota refresh the number disappears. Check the CLI sign-in and network. For weather, check the shortcut’s name, permissions and output.
- **Sound works but the display does not**. Make sure the original speaker is connected to the Mac and no other controller holds its serial channel. Allow Bluetooth for COBOX and wait for the automatic retry. If two speakers share the same name, leave only the intended one connected.
- **After sleep**. COBOX tries to restore the native clock on sleep and quit. It cannot update the speaker while the Mac sleeps or Bluetooth is disconnected. A disconnected display can retain its last frame.
- **Language**. Choose COBOX under **System Settings → General → Language & Region → Applications**, then reopen it. The weather description comes from Shortcuts and may use its own locale.

See [the device notes](docs/timebox.md) for hardware, controls, packet layout and related projects. See [security and privacy](SECURITY.md) for the trust boundaries and verification steps.

## Development

Run `swift test` for offline fixtures. The tests cover RGB444 packing, escape sequences, checksums, observed response formats, all quota percentages, reset handling, language resources, hourly weather parsing, session restoration, reconnection delays, offline guidance, icon state, accessory battery reporting, microphone and output restoration, task isolation, local metadata fixtures, quota pace, chimes and Coby frames. Run `./script/render_examples.sh` on macOS to regenerate the English pictures from sample data without connecting to the speaker or requesting account information.

COBOX is an independent project. Divoom, Apple and OpenAI have not endorsed it. [MIT license](LICENSE).
