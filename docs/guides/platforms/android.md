# Android

Robi2D builds an Android APK with karl2d's Android build tool. The build uses
GL ES for rendering and AAudio for sound. This guide covers the SDK setup, the
build commands, assets, saves, input, and CI.

Android is a build target, not the main development loop. Develop and test
gameplay with `make run` on the desktop, then check the APK on a device or an
emulator.

## Requirements

- Linux or macOS. Windows with MSYS2 is not tested yet.
- About 4 GB of free disk space for the SDK, NDK, and Java runtime.
- `curl`, `tar`, and `unzip`.
- The pinned Odin compiler. `make odin` downloads it into `.tools/`.

You do not need Android Studio.

## Install the SDK

From this repository:

```sh
tools/setup-android.sh
```

In a game repository that vendors the engine:

```sh
./vendor/robi2d/tools/setup-android.sh
```

The script runs karl2d's downloader. It asks before it accepts Google's Android
SDK license. CI uses `--yes`.

The downloader installs into the engine's `vendor/karl2d/build_android/sdk`.
In this repository that is `vendor/karl2d/build_android/sdk`. In a game
repository it is `vendor/robi2d/vendor/karl2d/build_android/sdk`. The table
below lists the contents relative to that root:

| Path | Contents |
|---|---|
| `platform-tools/` | `adb` |
| `build-tools/` | `aapt2`, `d8`, `zipalign` |
| `platforms/android-36/` | Android platform |
| `ndk/` | Native Development Kit |
| `jre/` | Java runtime for the bundler |
| `debug.keystore` | Debug signing key |

The setup skips packages that already exist, so rerunning it is cheap. A vendor
sync deletes the directory. Run the setup again after `tools/sync_vendor.sh`.

The SDK uses the `ODIN_ANDROID_SDK` and `ODIN_ANDROID_NDK` environment
variables. karl2d's tool also checks `ANDROID_HOME` and `ANDROID_NDK_HOME`.

## Build

```sh
make android
```

The APK is at `bin/android/examples.apk`. The first build also downloads the
Odin compiler if it is missing.

Set the ABI with `ANDROID_ABIS`:

| Host | `ANDROID_ABIS` |
|---|---|
| Phone or tablet | `arm64-v8a` (the default) |
| x86_64 emulator | `x86_64` |
| Older phone | `armeabi-v7a` |
| Both a phone and an emulator | `arm64-v8a,x86_64` |

The build reads `ANDROID_ARGS` for extra flags, for example
`ANDROID_ARGS=-o:speed`.

## Run

Enable USB debugging on the device, connect it, and run:

```sh
make android-run
```

This builds the APK, installs it with `adb`, and starts the app. To install by
hand:

```sh
adb install -r bin/android/examples.apk
adb shell monkey -p com.karl2d.examples 1
```

The package name comes from the game directory name. The examples package is
`com.karl2d.examples`. A custom manifest at `game/<name>/android/AndroidManifest.xml`
overrides the default and its package. A directory name that starts with a
digit or underscore does not form a valid package segment, so that game needs a
custom manifest.

### Emulator

Install an x86_64 system image, start the emulator, then build for that ABI:

```sh
make android ANDROID_ABIS=x86_64
adb install -r bin/android/examples.apk
```

Build the shared probe and run it on the emulator:

```sh
make android GAME=smoke_probe ANDROID_ABIS=x86_64 ANDROID_ARGS=-debug
make check-android
```

`make check-android` runs `bin/smoke android`. It installs the probe APK, checks
its markers and rendered frame, taps the screen, presses Back, pauses and
resumes the app, checks clean quit and debug leaks, and force-stops the app at
the end.

## Assets

`make android` copies the game's `assets/pack` into the APK. A game that keeps
its pack elsewhere sets `ANDROID_ASSETS`:

```sh
make android ANDROID_ASSETS="-assets:path/to/pack"
```

The tool copies each `-assets:` path into the APK at the same relative path.
The path must be inside the game directory.

At run time the APK assets appear under `/android_asset`. The engine reads
`texture_load_from_file`, `image_load_from_file`, `shader_load_from_file`, and
`audio_clip_load_from_file` from that root first, then from the plain path. A
game passes a path relative to the game directory:

```odin
texture, err := engine.texture_load_from_file("assets/pack/sprites/hero.png")
```

Audio streams use karl2d's reader, which also checks `/android_asset`.

Shaders and other files loaded with `#load` are embedded at compile time and
work without the asset copy.

## Saves

The default save root is `.saves`. On Android the Odin app glue sets the working
directory to the app's files directory, so the path resolves to:

```
/data/data/<package>/files/.saves/<app>/<file>
```

No storage permission is needed. The write is atomic because the temporary file
and the rename stay on the same filesystem.

The saves are private to the app. An uninstall removes them. Android's default
auto-backup includes the files directory, so a device transfer can restore the
saves. A game that must opt out sets `android:allowBackup="false"` in a custom
manifest.

The `--save-dir` flag does not work on Android, because `os.args` holds only the
package name. `ROBI2D_SAVE_ROOT` works if the game sets it before the first
save.

Do not use shared storage for saves. Use it only for an explicit export feature,
where the game can ask the user for a destination.

## Input and lifecycle

Touches arrive as `engine.Touch` values through `engine.touch_get_all`.
karl2d starts with `.Touch_To_Mouse`, so taps also arrive as left mouse clicks
and the existing UI works. Set `.None` when a game reads touch and mouse
separately:

```odin
engine.touch_set_mouse_emulation(.None)
```

### Back button

`make android` uses the Android default: Back ends the activity, and the engine
receives a close event. Call this once at startup to make Back send Escape
instead:

```odin
engine.back_button_set_mode(.Escape)
```

The examples use `.Escape`, so Back opens the pause overlay. A template game
that also binds Quit to Escape quits through the game's binding.

### Suspend and resume

When the user presses Home or the system pauses the activity, karl2d blocks the
frame loop and suspends audio. On resume it restarts audio and resets the frame
time, so a long pause does not produce one huge frame delta. The game does not
need a resume hook.

## Command-line flags

Android starts the app without command-line arguments. `os.args` holds only the
package name. Flags such as `--example`, `--shot`, `--scenario`, and
`--save-dir` do not work. Use in-game settings or an environment variable that
the game reads at startup.

## CI

`.github/workflows/gate.yml` has an `android` job. It runs on `ubuntu-24.04`,
installs the SDK with `tools/setup-android.sh --yes`, and builds the shared
probe APK for `x86_64` in debug mode. The emulator uses the API 30 `aosp_atd`
image, which is lighter and faster than a full Google APIs image.

The emulator script runs `make check-android`. The tool starts
`game/smoke_probe` and checks APK asset reads, saves under app storage, audio
clip loading, touch, Escape from Back, pause and resume, clean quit, the
rendered color pattern, and leaked allocations in the debug build.

The job enables KVM before the emulator and allows software emulation as a
fallback. A failure screenshot is written to `bin/smoke-android-failure.png`
and uploaded as an artifact.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `Could not find the Android SDK` | Run `tools/setup-android.sh` or set `ODIN_ANDROID_SDK` |
| `Could not find the Android NDK` | The setup was interrupted; run it again |
| `INSTALL_FAILED_NO_MATCHING_ABIS` | Build for the device ABI, for example `ANDROID_ABIS=x86_64` |
| The app starts to a black screen | Check `adb logcat` for a shader or GL error; the emulator needs GL ES 3 |
| `load "assets/..."` fails | Check the `-assets:` path and that it is inside the game directory |
| Sound does not play on the emulator | AAudio may fail to open a stream; karl2d falls back to silent audio and the app keeps running |
| The build cannot find `odin` | Run `make odin`, or set `ODIN` to the compiler path |

Useful commands:

```sh
adb logcat -s com.karl2d.examples
adb exec-out screencap -p > android.png
adb shell am force-stop com.karl2d.examples
```

## Limits

- There is no clipboard on Android yet.
- karl2d does not report gamepads that connect after startup.
- The build produces an APK. An `.aab` for Google Play is not part of this
  repository.
- Windows as an Android build host is not tested.
