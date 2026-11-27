# Thermo Logger: hand-off

This document is everything needed to pick the project up cold: what it is, the
hardware, how the sensor protocol works, how the code is laid out, every
decision made so far and why, the machine setup, what is tested, and what is
still open.

Last updated: 2026-11-27. State matches the commit this file ships in.

---

## 1. What the project is

An Android app (Flutter) that reads a **CX0726 Bluetooth hygrometer** and:

- shows live temperature and humidity,
- downloads the sensor's own stored history, so nothing is lost while the phone
  is away,
- keeps its own log on the phone,
- shows it as a collapsible log and interactive charts (Day / Week / Month /
  Year),
- exports chosen times (or everything) to CSV or Excel,
- raises notifications when readings cross limits (OR / AND rules),
- works in English and Arabic (right-to-left), following the phone's language
  or a manual choice.

The owner used the official SensorBlue app and WatchFlower before. The goal
was to match their graphs and do better, plus export and alerts.

Two later goals are **not built yet** (section 10): a portable Windows exe,
including one that runs on Windows XP.

---

## 2. Hardware

### Sensor
- Label: **CX0726.Hygrometer**, square, white, LCD, buttons for **Pair** and
  **C/F** on the back.
- Advertises as **`ThermoBeacon`**. It is the same family as the Brifit / ORIA
  ThermoBeacon sensors that open-source tools support.
- Address of the owner's unit: `6F:8E:00:00:02:45`.
- Broadcasts about once a second.
- Has its own memory: one record every **10 minutes**, fixed in firmware. No
  known command changes it.
- Battery reads about 3130 mV, which shows as 100 %.

### Phones used for testing
| Phone | Model | Android | Notes |
|---|---|---|---|
| Samsung Galaxy S25 Ultra | SM-S938B | 17 (API 37) | Main test phone. Wireless debugging. |
| Samsung Galaxy A22 | SM-A225F | 13 (API 33) | 720×1600, density 320 → **360×800 dp**, system font **1.3×**. Must be supported. Wireless debugging. |

### PC
- Windows 11 Pro.
- USB Bluetooth: **TP-Link Bluetooth USB Adapter** (VID 3625, PID 010B). This
  does BLE through the Windows Bluetooth stack only; it is **not** a serial
  (COM port) dongle, which matters for the XP plan.

---

## 3. Sensor protocol (verified on the real device)

The decoder lives in [`lib/protocol.dart`](../lib/protocol.dart), and
[`test/widget_test.dart`](../test/widget_test.dart) checks it against bytes
captured from the owner's sensor.

Reference used: `iskalchev/ThermoBeacon` on GitHub (`tb_protocol.py`,
`tbcmd.py`) and `Bluetooth-Devices/thermobeacon-ble` (parser). Both match what
the sensor actually sends.

### Advertisement (no connection needed)
- Name `ThermoBeacon`, advertised service `0000fff0-…`.
- Manufacturer data, 20 bytes, counting the 2-byte company id:

| Bytes | Meaning |
|---|---|
| 0–1 | company id / device code |
| 3 | `0x80` when the button is pressed |
| 4–9 | MAC address |
| 10–11 | battery, mV, little-endian |
| 12–13 | temperature, signed 16-bit LE, **÷ 16** |
| 14–15 | humidity, 16-bit LE, **÷ 16** |
| 16–19 | uptime in seconds since power-on, LE |

- A **22-byte** packet is the min/max summary; the app ignores it.
- Battery % uses the ThermoBeacon parsers' curve: ≥3000 mV = 100 %, then
  stepping down to 0 % at 2450 mV.

### GATT (history download)
- Service `FFE0`. Write commands to **`FFF5`**, replies arrive as notifications
  on **`FFF3`**. MTU is 23 on this sensor.
- `01` (query) replies `01 <count u16 LE> …`, which is the number of stored
  records (for example `9e 01` = 414).
- `07 <offset u32 LE> <count u32 LE>` (dump) replies with
  `07 <offset u32> <n> <n × temp u16> <n × hum u16>`, about 3 records per
  notification.
- **Avoid command `02`: it resets the sensor and can wipe its history.** `03` is
  °C/°F, `04` is identify (beep/flash).

### Timestamps
The records carry **no timestamps**. The app works them out:
1. Logging interval = uptime ÷ (record count − 1), snapped to a standard value
   (that gives 600 s on this sensor).
2. Boot time = time the advert was received − uptime. It's stored per device
   and reused while within 30 s, so repeated syncs produce identical timestamps
   and duplicates are skipped.
3. Newest record = boot + ⌊uptime ÷ interval⌋ × interval, and each older record
   is one interval earlier.

A drift of a few minutes is possible. It has not been checked against the
sensor's own clock.

---

## 4. Architecture

Flutter, Android only for now. Package `com.ahmed.thermo_logger`, display name
"Thermo Logger" / "مسجّل الحرارة".

| File | What it does |
|---|---|
| [`main.dart`](../lib/main.dart) | Start-up (DB, saved language, alerts, daily times), theme, locale and RTL, **text-scale cap**, bottom navigation (Live / Log / Charts), Settings button. |
| [`ble_service.dart`](../lib/ble_service.dart) | All Bluetooth: one long-running filtered scan for live data, the live-update speed, the app's own 1-minute logging, history sync over GATT, the watchdog, status codes. |
| [`protocol.dart`](../lib/protocol.dart) | Byte decoding and commands (section 3). |
| [`db.dart`](../lib/db.dart) | SQLite (`thermo.db`). Table `readings(dev, ts, t, h, live)` with primary key `(dev, ts)`, and table `meta(k, v)` for settings. Holds the append-only and replace-range merges, nearest lookup and range queries. |
| [`live_page.dart`](../lib/live_page.dart) | Big readings, the speed toggle, sensor details, pull-down for a quick refresh. |
| [`log_page.dart`](../lib/log_page.dart) | Collapsible Year › Month › Day › Hour log with pinned headings. Pull-down does a full history re-download. |
| [`charts_page.dart`](../lib/charts_page.dart) | Stacked temperature and humidity charts, crosshair, Day/Week/Month/Year, the daily-times overlay filter. |
| [`export_page.dart`](../lib/export_page.dart) / [`export.dart`](../lib/export.dart) | Daily-times picker, preview with nearest matching and flags, CSV/XLSX through the Android share sheet. |
| [`daily_times.dart`](../lib/daily_times.dart) | The N chosen times of day (default 9:00 AM and 9:00 PM), shared by the Month chart, the chart overlay and the export. |
| [`alerts.dart`](../lib/alerts.dart) | Limit rules, the notification permission check, posting notifications. |
| [`settings_page.dart`](../lib/settings_page.dart) | Language, app logging, alerts, blocked-notification notice. |
| [`l10n.dart`](../lib/l10n.dart) | **Every visible string** in English and Arabic (class `S`). |
| [`ui.dart`](../lib/ui.dart) | 12-hour time formatting (AM/PM, ص/م), `Agg` (running avg/min/max). |

### Data flow
1. **Live:** one Bluetooth scan stays open, filtered on service `FFF0`.
   - Every broadcast goes to `_onAdvert`.
   - The screen and alerts update at most every *live speed* seconds.
   - Every broadcast is also fed to the app's own logger.
2. **App log:** periods line up with the clock (1 minute by default). By default
   each period stores the **average** of every broadcast heard in it; a
   snapshot option exists. Rows are saved with `live = 1`.
3. **History sync:** connect, write `01` to get the count, then `07` in blocks
   of up to 30, re-asking from the first missing offset (up to 5 stalls). The
   records are timed as in section 3 and saved with `live = 0`. It runs 4 s
   after start, then every sensor interval (10 min).
4. **Merging the two sources:**
   - **Default (append-only):** a sensor record is skipped if the app already
     has a reading within half an interval of it.
   - **Forced, by pulling down on Log:** everything inside the time range the
     sensor covers is deleted and replaced by the sensor's records. Data
     outside that range is kept.

### Watchdog and scan rules (learned the hard way)
- **Android throttles apps that start scans too often**, roughly 5 starts per
  30 s.
  - When it does, the scan still reports success but delivers nothing, so the
    app wrongly showed "Bluetooth scan error".
  - The fix is to never restart a running scan. Pull-to-refresh on Live reuses
    the open scan and waits up to 4 s for the next broadcast.
  - `_listen` also keeps its own count and never starts more than 4 scans in 30 s.
- **Unfiltered scans pause when the screen is off.** The scan filters on `FFF0`
  for that reason.
- A **watchdog** (every 15 s) restarts the scan if nothing has been heard for
  45 s. After 60 s of silence, Live says "Not hearing the sensor. Is it nearby?"
- A failed connection is reported as *disconnected*, not as an error. Sync now
  fails straight away instead of waiting out its 3-minute timeout.

---

## 5. Feature decisions (the owner's choices)

| Topic | Decision |
|---|---|
| Framework | **Flutter**, chosen for hot reload, charts, CSV/Excel packages and an iOS option later. Native Android was considered and rejected. |
| BLE library | **`flutter_reactive_ble`** (BSD). `flutter_blue_plus` was dropped because v2.3 makes you declare a license (nonprofit/commercial) and the owner preferred a permissive library. |
| Testing device | A real phone over **wireless debugging**. The emulator can't reach Bluetooth. |
| Languages | English and **natural Arabic** (Modern Standard, app-style, not word-for-word). Follows the phone's language, with a manual English/Arabic override. Full RTL. Notifications use the selected language (one channel per language). |
| Time format | **12-hour, AM/PM** everywhere (Arabic ص / م). |
| Live update speed | A **toggle at the top of Live: 1s / 5s / 10s / 30s / 1m**, default 5 s. The old Real-time/Balanced/Saver/Custom section was removed from Settings. Faster speeds use more battery. |
| App logging | **1 minute minimum** (options 1, 2, 5, 10, 15, 30, 60 min), default 1 min. **Average of the period** by default, snapshot optional. |
| Sensor memory interval | Shown separately as "Sensor memory interval: 10 min". It's fixed in firmware and fills gaps while the phone is away. |
| Pull-down | **Live:** a quick single fresh reading (no connection). **Log:** a full history re-download that replaces the sensor's range. |
| Log layout | Collapsible Year › Month › Day, with **hour rows** as the last level (avg, min–max). Each heading shows its own avg and min–max. The headings stay pinned. The look follows the history list in `Error-404v2/SalaryCalculator` (`css/history.css`, `js/ui/collapsibles.js`). |
| Charts | Temperature and humidity stacked on one time axis. Press and drag moves a crosshair, and the legend at the top updates. Day = full log, Week = 30-minute averages (week starts Saturday in Arabic, Monday in English), Month = the chosen daily times, Year = monthly averages. |
| Chart filter | On Day and Week, a **"Only these times"** chip draws rings at the chosen daily times **on top of** the full line, a second layer. It does not remove data. |
| Export | **N exact times a day for a chosen month**, picked as chips with "+ Add time" (default 2: 9:00 AM and 9:00 PM). The free-form text box was rejected as bad UX. If there is no reading within half an interval, the nearest before or after is used and the row is flagged with how far off it is. CSV has a UTF-8 BOM so Excel shows Arabic correctly. XLSX stores numbers as numbers. "Export all" is also available. |
| Alerts | Upper and lower limits for temperature and humidity, with a blank field meaning ignored. A single **Off / OR / AND dropdown** sits between the temperature and humidity rows. AND = both readings out of range. Cooldown default 30 min. Test button. |
| Background recording | Wanted as a **Settings switch, off by default** (foreground service with a permanent notification). **Not built yet.** |
| Big fonts | Text follows the system font size, **capped at 1.15× on narrow screens (< 400 dp) and 1.35× otherwise**. Dense rows scale down to fit. Driven by the A22 at 1.3×. |
| Windows | A portable exe with its database **in the same folder**, and it must run on **Windows XP**. See section 10. |

---

## 6. Build and run

### Toolchain (on this PC)
| Item | Location |
|---|---|
| Flutter 3.50.1 stable | `C:\dev\flutter` |
| JDK 17 (Microsoft OpenJDK) | `C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot` |
| Android SDK (platform 36 and 37.0, build-tools 36.1.0, NDK 28.2) | `C:\dev\android-sdk` |
| MinGW-w64 GCC 15.2 (owner's own, x86_64 UCRT) | `C:\dev\mingw64` |

`JAVA_HOME`, `ANDROID_HOME` and PATH are set for the user, and
`flutter config` points at the SDK and JDK.

### Android build settings and why
- `compileSdk = 37`: `permission_handler` and `reactive_ble_mobile` need SDK 37.
- `isCoreLibraryDesugaringEnabled = true` plus `desugar_jdk_libs 2.1.5`: needed
  by `flutter_local_notifications`.
- `kotlin.incremental=false` in `android/gradle.properties`: the project is on
  D: and the pub cache is on C:, and Kotlin's incremental caches break across
  drives.
- The manifest has `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH_CONNECT`,
  the legacy permissions up to API 30, and `POST_NOTIFICATIONS`.

### Commands
```sh
flutter analyze lib test          # should report no errors or warnings
flutter test                      # 53 tests: protocol + layout
flutter build apk --debug
```

**Installing over Wi-Fi:** `adb install` failed silently here. This works:
```sh
adb push build/app/outputs/flutter-apk/app-debug.apk /data/local/tmp/tl.apk
adb shell pm install -r /data/local/tmp/tl.apk
adb shell rm /data/local/tmp/tl.apk
```
Keep the phone's **screen on** while copying: when it locks, the Wi-Fi debug
link drops mid-copy ("device offline").

**Hot reload:**
```sh
flutter run -d <ip:port>
```
The previous session ran it with a pipe feeding `r` / `R`, so commands could be
sent to it.

### Wireless debugging
1. On the phone: Developer options → Wireless debugging → Pair with code.
2. `adb pair <ip:pairPort> <code>`
3. `adb connect <ip:connectPort>` (shown on the Wireless debugging screen, or
   via `adb mdns services`).

Ports change after each reboot.

### Known build issue
`flutter build apk --release --target-platform android-arm64` **failed**, and
the cause hasn't been looked at. The debug build works.

### Duplicate adb
Three adb copies are on this PC (`C:\dev\platform-tools`, the SDK's, and
scrcpy's). They restart each other's server and drop the connection. The owner
chose to **keep** `C:\dev\platform-tools` as it is.

---

## 7. Testing status

### Automated (all passing)
- **Protocol tests** (`test/widget_test.dart`): the advert, the 22-byte packet
  being ignored, the query count, a history chunk, the dump command and
  interval inference, all on real captured bytes.
- **Layout tests** (`test/layout_test.dart`):
  - 48 cases covering log headings, hour rows and the big Live readings.
  - Widths 320 / 360 / 412 dp, font scale 1.0 / 1.15 / 1.3 / 1.5, English and
    Arabic.
  - Worst-case values, such as −12.5° to 29.5° and 100 %.
  - A deliberately over-wide control row was checked to fail, so the tests do
    catch overflow.

### Checked on the S25 Ultra
- Live readings, battery and signal.
- History download: 414 to 455 records, from 2026-11-19 11:48 PM.
- Arabic and RTL on the Live, Charts and Export screens.
- Day chart drawing.
- The Export time picker (add 12:00 PM, the sentence updating to "3 times a
  day") and its preview.
- The pull-to-refresh fix: 12 pulls with no scan error.
- The Off/OR/AND dropdown.
- 12-hour times in the Log.

### Checked on the A22
- The install works.
- Seen overflowing before the fix: the log headings showed "RIGHT OVERFLOWED".

### Not checked on a phone yet
- The font-size cap and fit fixes on the A22.
- The notification permission fix (the A22 says notifications are blocked).
- The Live speed toggle.
- The 1-minute logging limit.
- The chart's daily-times overlay.
- The Week view.
- Real CSV/XLSX files opened in Excel.
- The Log screen in Arabic.
- Recording with the **screen off**: the filtered scan and watchdog were added
  for this, but not proven.

---

## 8. History (how we got here)

1. **Planning.** The owner chose Flutter, a real phone over the emulator, and
   wireless debugging on the S25.
2. **Setup.**
   - Flutter, JDK 17, the Android SDK, platform 36/37 and the NDK were
     installed.
   - The build failed four times. In order, the causes were: the NDK missing;
     the `flutter_blue_plus` license argument (so the library was switched); a
     Kotlin cross-drive cache error; and compileSdk 37 being required.
3. **Reverse engineering.**
   - A BLE explorer screen scanned and dumped the GATT services.
   - The sensor turned out to be a ThermoBeacon.
   - Writing `01` and `07` to `FFF5` returned the count and history, which
     matched the open-source decoders.
4. **Milestone 1:** live readings, history sync, timestamp inference, SQLite,
   Live and Log screens.
5. **Owner requests along the way:**
   - pull-to-refresh, and the append-by-default vs forced-replace rule;
   - alerts with OR/AND; Arabic and English; the update speed;
   - collapsible log with pinned headings in the SalaryCalculator style, down
     to hour level;
   - quick refresh on Live vs full refresh on Log;
   - 12-hour time; the app logging interval with average vs snapshot; the Week
     view; the Off/OR/AND dropdown;
   - notifications in the selected language; screen-edge safe areas;
   - the structured daily-times export instead of a free-form box (from the
     owner's sketch);
   - 1-minute minimum logging; the Live speed toggle; the chart overlay layer;
   - A22 support with big-font fitting; fixing the notification block.
6. **Bugs found and fixed:**
   - The scan "error" after a few pulls was Android's scan throttling.
   - Live updates stopped when the screen went off, because unfiltered scans
     pause. The filtered scan and watchdog were added for that.
   - A sync stuck for 3 minutes on a failed connect.
   - Overflow at large font sizes.
   - Notifications not appearing on Android 13 until the app asked for
     permission.
7. **The Windows exe and XP were discussed**, with the decisions in section 10.
   No code has been written for it yet.

---

## 9. Open items, in suggested order

1. **On a phone:** install the current build on both phones, then check:
   - the A22 font fit;
   - the notification permission flow (Settings shows a red notice with "Open
     settings" when blocked);
   - the speed toggle, the chart overlay, the Week view, the Log in Arabic;
   - a real CSV/XLSX opened in Excel.
2. **Recording with the screen off:** leave the phone locked for 10+ minutes,
   then check Log for gaps.
3. **The background-recording switch:** a Settings option, off by default,
   using an Android foreground service with a permanent notification.
4. **Cap the "nearest reading" reach in export.** Today a time with no data
   uses a reading days away and flags it. Proposed: 1 hour, or the same day,
   then show "No data". **The owner hasn't chosen yet.**
5. **Fix the release build failure**, then build the release APK.
6. **Windows:** section 10.
7. **Cleanup:** [`HOUSEKEEPING.md`](HOUSEKEEPING.md).
   - `pubspec.yaml` lists `material_ui`, but no code imports it. The analyzer
     suggests it for the `material.dart` deprecation notices. **Ask the owner
     before removing it**, as they may have added it on purpose.

---

## 10. Windows exe and XP (decided, not built)

Requirements:
- a **portable** exe that runs from a folder;
- its **database lives in that folder**, and is reused on every run;
- it must run on **Windows XP**;
- it reads the sensor directly.

Findings and decisions:
- **Flutter can't target XP**, since Flutter desktop needs Windows 10+. It also
  needs Visual Studio's C++ tools, which the owner doesn't want. So **the
  Windows app is a separate program, not Flutter.**
- **Toolchain chosen:** C + MinGW + SQLite, with the native Win32 UI and no
  runtime to install.
  - The owner's `C:\dev\mingw64` (GCC 15.2, x86_64, **UCRT**) builds exes that
    **won't start on XP**.
  - The owner chose **WinLibs i686 msvcrt** for the XP build. It is to be
    unpacked to `C:\dev\mingw32` and is **not downloaded yet**.
- **XP has no Bluetooth Low Energy support**, and the TP-Link adapter has no
  COM port, so an XP program **can't read the sensor through it**. The owner
  confirmed the TP-Link adapter is the only Bluetooth hardware they have.
- **Open choice for the owner:**
  1. buy a BLE **serial** dongle such as the Silicon Labs BLED112 (shows up as a
     COM port and speaks BGAPI), so one exe reads the sensor on both XP and
     Windows 11;
  2. make the XP app **viewer only**, opening its folder DB and importing phone
     exports;
  3. **both**: the viewer first, dongle support later. This was recommended.
- The database format would match the phone's (`readings` and `meta` tables),
  so files can move between the two apps.

---

## 11. Things for the owner to note

- **Rotate the API token** in `C:\Users\ahmed\.claude\settings.json`; it was
  shown in a chat session.
- Revoke wireless-debugging pairings on both phones when finished.
- The A22's screen timeout was set to 10 minutes for testing. Set it back in
  Display settings if you like.
- Web search didn't work in the development sessions: the owner's API proxy
  (LiteLLM, routed to Bedrock) rejects the web search tool. Plain HTTP fetches
  worked.
