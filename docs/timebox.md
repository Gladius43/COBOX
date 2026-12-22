# Original TimeBox field notes

## Which device?

The label reads **Model: Timebox**, **FCC ID: A8ITIMEBOX**, **5 V / 1 A**. [Divoom’s product page](https://www.divoom-gz.com/product/timebox) dates this model to 2016. [FCC equipment records](https://fccid.io/A8ITIMEBOX) identify the product family. The label alone cannot establish the board revision, processor, memory size, installed firmware or remaining battery capacity of an individual unit.

The hardware includes an 11 × 11 RGB LED matrix, 3-inch full-range driver, 5 W output with DSP, passive radiator, FM tuner, microphone, temperature sensor, Bluetooth 4.0, AUX input and output, and a Micro-USB charging socket. The original battery rating is 2,500 mAh at 3.7 V. The manufacturer's battery-life estimate describes a new unit.

## Physical controls worth keeping

These are device functions from [Divoom’s guide](https://www.divoom-gz.com/Article/detail/id/59.html) and [the original manual](https://fccid.io/m/319cd1680fab642051890a5c3e5b97a62ccbd3d196549071680ba677c0127167.pdf). Pause COBOX output first if you want to keep a native mode on screen.

| Task | Controls |
| --- | --- |
| Battery level | Press power briefly. Holding it switches power. |
| Light | Hold + or − to adjust brightness. Hold either track arrow to change the effect or color. A short press on Snooze changes the view. |
| Manual alarm | Hold the source button, switch hours and minutes with the arrows, change the value with + or −, confirm with Play and exit with the source button. Snooze in setup deletes the manual alarm. |
| Voice memo | Hold Snooze to start recording and press it again to stop. The device holds one short recording. Playing it can clear it. |
| FM | Select radio with the source button, hold Play to scan, then use the arrows for stations. A 3.5 mm lead in AUX IN can serve as an antenna. |
| Audio | A short press on + or − changes the volume. Play also handles calls. AUX OUT can feed another speaker in AUX mode. |

The original companion software also offered animations, equalizer effects, sleep sounds, progressive light and sound alarms, station presets, event icons and mini-games. COBOX implements the display controls listed in its README. COBOX can protect the Mac’s normal audio routes and send its own event sounds to the Bluetooth speaker. It leaves alarms, FM settings, voice recordings and firmware alone.

## How the display link works

Divoom describes separate audio and light connections for its original companion app. On the tested Mac, the paired **TimeBox-audio** device also advertised a serial service on RFCOMM channel 4. IOBluetooth opened that service directly. The device sent an unframed HELLO greeting and acknowledged custom frames and native view changes. No separate BLE pairing was required in this setup.

[The community protocol notes](https://github.com/MarcG046/timebox/blob/master/doc/protocol.md) and [ScR4tCh’s implementation](https://github.com/ScR4tCh/timebox) document the message format. These commands are model-specific.

| Purpose | Command bytes before framing |
| --- | --- |
| Static image | `44 00 0A 0A 04` plus 182 bytes of packed pixels |
| 24-hour clock | `45 00 01` |
| Temperature in Celsius | `45 01 00` |
| Positive response | `04 <command> 55` plus optional data |

Pixels are ordered left to right, top to bottom. Each red, green and blue channel occupies four bits. The earlier channel occupies the low nibble. The last unused nibble is zero. The wire frame contains a little-endian length, command and arguments, and a little-endian 16-bit byte sum. Reserved bytes 01, 02 and 03 are escaped before adding the start and end markers. COBOX waits for a valid response before sending the next frame. Acknowledgment confirms receipt. It cannot detect a failed LED.

## Bluetooth device icon and firmware

The original speaker reports Bluetooth Class of Device `0x240404` (audio/video, wearable headset). macOS consequently displays its generic headphone icon in Bluetooth settings. A loudspeaker class has minor value 5 rather than 1. [Bluetooth Assigned Numbers](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html).

Apple exposes [the remote class of device](https://developer.apple.com/documentation/iobluetooth/iobluetoothdevice/classofdevice) as a read-only property. Apple's model-specific icons and generic audio icons are supplied with the operating system. COBOX draws its own TimeBox symbol in the menu bar. [Signed system volume](https://support.apple.com/guide/security/signed-system-volume-security-secd698747c9/web) protects these OS resources.

Divoom’s original [product page](https://www.divoom-gz.com/product/timebox) mentions hardware and software updates. The [REvoom archive](https://divoom.2a03.party/fw/) reports USB flashing kits for the original TimeBox but does not publish them. Its [OTA archive](https://divoom.2a03.party/fw/versions.html) covers later models. A [historical FHEM discussion](https://forum.fhem.de/index.php?topic=81593.0) describes an older firmware tool. A compatible and recoverable custom firmware for changing the original unit's Bluetooth class has not been verified.

## Other projects and experiments

- [MarcG046/timebox](https://github.com/MarcG046/timebox) includes scrolling text and Conway’s Game of Life. Sending successive frames can produce a ticker or a silent build-status light.
- [Home Assistant’s original TimeBox notifier](https://community.home-assistant.io/t/custom-component-divoom-timebox-notifier/35192) showed scheduled weather symbols. Treat the thread as a historical example.
- [divoom-minitoo-codex](https://github.com/AFrayde01/divoom-minitoo-codex) displays Codex usage on MiniToo and TimeBox Mini. Its [device discovery](https://github.com/AFrayde01/divoom-minitoo-codex/blob/main/src/divoom_minitoo_codex/discovery.py) targets those models.
- [Timebox Desk](https://github.com/AleksandarDev/timebox-desk) provides menu bar controls for a 16 × 16 Evo. Its frames are a different size.
- [hass-divoom](https://github.com/d03n3rfr1tz3/hass-divoom/issues/100) discusses original TimeBox compatibility and using a separate Bluetooth bridge. A controller that stays awake can be useful when the Mac sleeps.

COBOX focuses on the original model, a fixed weekly percentage and local macOS controls. It makes no claim to be the first project to use a Divoom display for Codex.
