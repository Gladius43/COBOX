# COBOX

<img src="docs/app-icon.png" width="120" align="right" alt="COBOX app icon, inspired by the original red TimeBox speaker">

**See your remaining weekly Codex allowance on the original Divoom TimeBox.** COBOX is a native macOS menu bar app for the 11 × 11 Bluetooth speaker. The Codex percentage is available in the menu while you switch the LEDs to a forecast, clock, room thermometer, focus timer or pixel drawing. The compact menu bar shows the TimeBox connection state and, when operating on battery power, its reported charge.

<p align="center"><img src="docs/led.png" width="656" alt="Three 11 by 11 frames showing 73 percent remaining, rain and 8 degrees Celsius, and a yellow smile"></p>

The original TimeBox has 121 LEDs. Two large digits leave room for a bar at the bottom. When the allowance is full, all three digits of 100 fit. The bar is approximate. The number is the remaining percentage reported by Codex after subtracting usage.

## Compatibility

| Component | What to check |
| --- | --- |
| Speaker | Original Divoom TimeBox, model **Timebox**, FCC ID **A8ITIMEBOX**, paired as **TimeBox-audio**. The Mini and Evo are separate models and are untested here. |
| Mac | macOS 13 or later is the deployment target. Tested on Apple silicon with macOS 15 and Swift 6.2. Use a recent Xcode with the macOS SDK. |
| Codex | An installed, signed-in Codex CLI with access to account limits. COBOX checks the ChatGPT and Codex app bundles, then the usual Homebrew paths. |
| Weather | Optional. Apple Shortcuts supplies the forecast for the next full hour in Kyiv, Ukraine. Python 3 is only needed to generate the shortcut. |

COBOX uses SwiftUI, AppKit and IOBluetooth. The Swift package has no third-party dependencies. The app runs in the menu bar, with no Dock icon. The interface follows the preferred macOS language, with English and Ukrainian translations.

<p align="center"><img src="docs/menu-status.png" width="530" alt="TimeBox menu bar examples for battery operation, USB power, connecting, offline and paused states, in light and dark appearance"></p>

The menu bar icon uses a small TimeBox silhouette with a lit matrix, three dots, a slash or pause bars to indicate the connection state. When the speaker reports battery operation, its charge percentage appears beside the icon. On USB power, only the icon appears. COBOX reads the accessory power information reported by macOS. Some original TimeBox units report a level without a reliable charging flag. In that case the icon stays compact, the reported level remains visible inside the menu, and **Power source** lets you select USB or battery manually. The manual selection applies only when power state is unknown.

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
  <img src="docs/menu.png" width="365" alt="English COBOX menu showing a weekly quota, the reset date, six display choices and the forecast">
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

## Automatic reconnection

Once the TimeBox is paired, COBOX attempts to open its serial Bluetooth connection at launch and after Mac wake. Bluetooth discovery runs in the background. Failed attempts back off by 15, 30 and 60 seconds. An idle display is confirmed again every minute, so a silent connection failure can be detected. A successful connection restores the chosen mode.

When the speaker remains unavailable for 12 seconds, a small dismissible guide appears. The same steps are available in the menu while TimeBox is offline. Use **Try again** to request an immediate attempt. For a fully powered-off speaker, turn it on first. COBOX releases the connection while display output is paused.

<p align="center"><img src="docs/connection.png" width="382" alt="Offline connection guide with power and Bluetooth troubleshooting steps and retry button"></p>

## Keep your usual sound output

Bluetooth audio can cause macOS to choose TimeBox as the default output when it connects. **Keep sound off TimeBox** is enabled by default. COBOX observes the default sound output and system alert output via Core Audio, and restores your last available output if macOS selects TimeBox. It falls back to the Mac's built-in output if necessary. This also applies when display updates are paused. macOS may select TimeBox briefly before COBOX receives the route-change event. Protection needs COBOX running and the Mac awake. Turn the switch off if you want to select TimeBox as your speaker.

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

Run `swift test` for offline fixtures. The tests cover RGB444 packing, escape sequences, checksums, observed response formats, all quota percentages, reset handling, language resources, hourly weather parsing, session restoration, reconnection delays, offline guidance, icon state, accessory battery reporting and audio output selection. Run `./script/render_examples.sh` on macOS to regenerate the English pictures from sample data without connecting to the speaker or requesting account information.

COBOX is an independent project. Divoom, Apple and OpenAI have not endorsed it. [MIT license](LICENSE).
