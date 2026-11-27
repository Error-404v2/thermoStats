# Thermo Logger

An Android app (Flutter) for the **CX0726 / ThermoBeacon** Bluetooth
temperature and humidity sensor. It records readings, fills gaps from the
sensor's own memory, and shows them as a log, charts and exports, in English or
Arabic.

## Features

- **Live readings** straight from the sensor's broadcasts, with a speed toggle
  (1s / 5s / 10s / 30s / 1m).
- **History download** from the sensor's memory (one record every 10 min), so
  readings taken while the phone was away aren't lost.
- **App logging** every 1 minute or slower, saving the period's average (or a
  snapshot).
- **Log:** collapsible Year › Month › Day › Hour with avg and min–max, and
  pinned headings.
- **Charts:** temperature and humidity stacked, with a press-and-drag
  crosshair; Day / Week / Month / Year views and a daily-times overlay.
- **Export:** N chosen times a day for a month, using the nearest reading where
  there's no exact one (and flagging it), or everything, as CSV or Excel.
- **Alerts:** limits for temperature and humidity with Off / OR / AND rules,
  sent as notifications.
- **English and Arabic** (right-to-left), following the phone or chosen
  manually. 12-hour times.

## Build

Needs Flutter (stable), JDK 17 and the Android SDK (platform 37, NDK 28).

```sh
flutter pub get
flutter analyze lib test
flutter test
flutter build apk --debug
```

To install over Wi-Fi debugging when `adb install` fails silently:

```sh
adb push build/app/outputs/flutter-apk/app-debug.apk /data/local/tmp/tl.apk
adb shell pm install -r /data/local/tmp/tl.apk
```

## Documentation

- [docs/HANDOFF.md](docs/HANDOFF.md): full hand-off. Sensor protocol,
  architecture, every decision and why, setup, test status, history and open
  items.
- [docs/HOUSEKEEPING.md](docs/HOUSEKEEPING.md): what was installed or changed on
  the PC and phones, and the cleanup checklist.

## Status

The Android app works on a Samsung Galaxy S25 Ultra and installs on a Galaxy
A22. Recent fixes (big-font fit, notification permission) still need checking
on a phone. Background recording and the Windows / XP version aren't built
yet; see the hand-off's open items.
