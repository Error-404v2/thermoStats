# Housekeeping ledger

Everything installed or modified during setup, so it can be cleaned up once the app works.
Status: `KEEP` = needed to build/run the app. `TEMP` = remove at the end. `REVIEW` = ask the user.

## Installed on the PC
| Item | Location | Status |
|---|---|---|
| Flutter SDK (stable, git clone) | `C:\dev\flutter` | KEEP |
| Microsoft OpenJDK 17 (winget) | `C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot` | KEEP |
| Android SDK: cmdline-tools, platform-tools, platforms 35/36/37.0, build-tools 36.1.0, NDK, CMake | `C:\dev\android-sdk` | KEEP (prune unused platform/NDK versions at the end) |
| `cmdtools.zip` (download of the cmdline tools) | `C:\dev\cmdtools.zip` | TEMP, delete |
| Gradle caches and wrapper | `C:\Users\ahmed\.gradle` | KEEP (needed for builds; large) |
| Pub package cache | `C:\Users\ahmed\AppData\Local\Pub\Cache` | KEEP |
| Pre-existing adb (not mine) | `C:\dev\platform-tools` | KEEP, user's own. The SDK also has its own adb, so there are duplicates on PATH. Owner chose to keep it as is |
| Android NDK 28.2 (needed by the build) | `C:\dev\android-sdk\ndk` | KEEP |
| MinGW-w64 GCC 15.2 x86_64 UCRT (owner's own, pre-existing) | `C:\dev\mingw64` | KEEP, user's own |
| WinLibs i686 msvcrt (planned for the XP exe) | `C:\dev\mingw32` | NOT INSTALLED YET |

## Machine settings changed
| Change | Status |
|---|---|
| User env vars `JAVA_HOME`, `ANDROID_HOME` | KEEP |
| User PATH: added `C:\dev\flutter\bin`, `C:\dev\android-sdk\cmdline-tools\latest\bin`, `C:\dev\android-sdk\platform-tools` | KEEP (the SDK platform-tools entry duplicates `C:\dev\platform-tools`; REVIEW) |
| Flutter config: `android-sdk`, `jdk-dir`, analytics disabled | KEEP |
| `C:\Users\ahmed\.claude\settings.json`: I added and tried to revert `ANTHROPIC_SMALL_FAST_MODEL`. The user's later edit is now the live version | REVIEW: confirm the line is gone |

## On the phones (Samsung S25 Ultra and Galaxy A22)
| Item | Status |
|---|---|
| Wireless debugging pairing with this PC (both phones) | REVIEW: revoke under Developer options when finished |
| App `com.ahmed.thermo_logger` (debug build, both phones) | KEEP until the final release APK replaces it |
| `/data/local/tmp/tl.apk` | TEMP, deleted after each install |
| A22 screen timeout set to 10 minutes (for testing) | REVIEW: set back in Display settings |

## Project changes (`d:\projects\thermoStats`)
| Change | Status |
|---|---|
| Flutter project scaffold (Android only) | KEEP |
| `AndroidManifest.xml`: Bluetooth permissions, app label | KEEP |
| `android/gradle.properties`: `kotlin.incremental=false` (D: and C: drive cache bug) | KEEP |
| `android/app/build.gradle.kts`: `compileSdk = 37`, core library desugaring + `desugar_jdk_libs 2.1.5` | KEEP |
| `AndroidManifest.xml`: `POST_NOTIFICATIONS` | KEEP |
| `pubspec.yaml`: `flutter_reactive_ble`, `permission_handler`, `sqflite`, `path`, `path_provider`, `flutter_local_notifications`, `flutter_localizations`, `excel`, `share_plus` (`flutter_blue_plus` removed because of its license) | KEEP |
| `pubspec.yaml`: `material_ui` (not imported by any code) | REVIEW: ask the owner before removing |
| `lib/main.dart`: BLE explorer (probing tool) | DONE, replaced by the real app |
| `test/widget_test.dart`: default template test | DONE, now holds the protocol tests |
| `test/layout_test.dart`: layout and overflow tests | KEEP |
| `build/`, `.dart_tool/` | TEMP, regenerated, already git-ignored |
| This file | KEEP until the cleanup is finished |

## Final cleanup checklist
- [ ] Remove `C:\dev\cmdtools.zip`
- [ ] Remove unused SDK parts (older platforms, unused NDK versions) with `sdkmanager --uninstall`
- [x] Remove the BLE explorer code and the template test
- [ ] Remove unused packages from `pubspec.yaml` (`material_ui`: ask first)
- [ ] Delete `build/` and `.dart_tool/`
- [ ] Revoke wireless debugging pairing on the phone
- [ ] Confirm `settings.json` is as the user wants
- [x] Decide on the duplicate adb on PATH (owner: keep `C:\dev\platform-tools`)
- [ ] Revoke pairing and reset the screen timeout on the A22
- [ ] Rotate the API token in `C:\Users\ahmed\.claude\settings.json`
- [ ] Delete this file
