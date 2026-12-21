# Testing

Robi2D has five test levels. Pick the lowest one that proves the behavior.

| Level | Runs | Needs a device | Command |
|---|---|---|---|
| Unit | Pure procs and state | No | `make test-unit` |
| Integration | Drawing and input through a fake backend, window and screen through the nil platform | No | `make test-integration` |
| Game | Your game package | No, for pure logic | `make test-game GAME=my_game` |
| Headless smoke | The full frame loop | No | `make headless GAME=my_game` |
| Runtime smoke | The shared probe in a window, browser, or Android device | Android needs a device | `make check-native`, `make check-web`, `make check-android` |

## Engine tests

`engine/` has one `*_test.odin` file beside each module. They run in
`package engine`, so they can call private helpers. Tests use `@(test)` and
`core:testing`. A test names the behavior and uses the Given, When, Then shape:

Odin compiles `*_test.odin` files into normal builds too, even though it skips
their `@(test)` procs. Test-only `@(init)` procs and top-level setup still run
in the game process. Guard them with `when ODIN_TEST { ... }` so they take
effect only in `odin test`. The `ODIN_TEST` condition is false in normal builds
and true in tests. Mark test-only init procs `@(private)` as well.

```odin
@(test)
world_map_set_rejects_a_position_outside_the_extent :: proc(t: ^testing.T) {
	// Given a bounded map
	// When a position outside the extent is set
	// Then the call returns false and the tile is unchanged
}
```

`tests/integration/` covers the karl2d boundary. It replaces the render and
audio backend with `tests/integration/k2_fake.odin`, so it needs no GPU or audio
device. It builds with karl2d's nil platform
(`-define:KARL2D_PLATFORM=nil`), which supplies the window and screen
procedures with no display server. `setup_fake_k2` points karl2d at
`fake_platform_state`, so a test can set `width`, `height`, and `window_mode`
before the call.

Run both with `make test`. Run one suite with `make test-unit` or
`make test-integration`.

## Audio decode test

`tests/audio_stream/` decodes the OGG fixture under `tests/data/`. The test
initializes karl2d with the nil platform and the nil audio backend. It checks a
non-zero duration and a seek time, so it needs no sound device.

```sh
make test-audio
```

`make test` runs it with the other suites. The test does not play sound. A
manual playback check still uses `make run` on a machine with audio.

## Tool package tests

`tools/assetlib/` holds the deterministic asset helpers. It parses and marshals
manifests, writes PNG, WAV, and OGG files, builds preview images, and formats
check reports. OGG encoding goes through `ffmpeg`. The package has its own
`@(test)` procs. Run them with:

```sh
make test-tools
```

The OGG tests call a fake encoder built from `tests/fake_ffmpeg.odin`.
`make test-tools` builds one binary per mode into `bin/fake_ffmpeg_*`, so the
tests run the real child-process path on every platform. The pack build tests
call the real `ffmpeg`, so they need an ffmpeg with the `libvorbis` encoder.

`tools/assetc/` holds the CLI, and its tests cover usage errors and the build,
check, and preview exit codes. `make check` vets both packages with the same
flags as the other tools. `make test` runs `make test-tools`, so `make gate`
covers both packages too.

## Game tests

Put `@(test)` procs in your game package. `odin test` works even when the game
has a `main` proc, because the test runner supplies its own entry point.

```sh
make test-game GAME=my_game
```

A game test should call pure procs, not `engine_init`. Test scoring, inventory,
spawn rules, and tile selection this way. A test that needs a window belongs in
the headless level below.

## Headless smoke test

`make headless` builds the game with a nil platform and the nil render and
audio backends. It opens no window, needs no GPU, and needs no audio device.

```sh
make headless HEADLESS_FRAMES=120
```

The loop stops after `HEADLESS_FRAMES` frames. Use it to check that `init`,
`step`, and `shutdown` complete without a crash or a leak. Set the environment
and run it on a machine with no display:

```sh
unset DISPLAY WAYLAND_DISPLAY
make headless GAME=my_game HEADLESS_FRAMES=10
```

What headless does not do:

- It does not produce pixels, so it cannot check rendering.
- It does not deliver input events. A test that needs input should call the
  input layer directly, or wait for the input injection helper.
- It does not play audio. The nil audio backend accepts calls and drops them.

## Runtime smoke

`game/smoke_probe/` is one Odin app built for desktop, web, and Android. It
loads the probe image and audio clip, writes and reads a save, draws red, green,
blue, and white quadrants, and prints markers such as `smoke image ok` and
`smoke frame ok`. A failed check draws a full red frame and prints
`smoke failure: <reason>`.

`tools/smoke` builds to `bin/smoke` and drives the probe on every target. It
checks the PNG pixels with `core:image/png` instead of `ffmpeg`, serves the web
build with a small Odin HTTP server instead of `python`, and keeps the failure
screenshots under `bin/`.

```sh
make check-native
make check-web
make android GAME=smoke_probe ANDROID_ABIS=x86_64 ANDROID_ARGS=-debug
make check-android
```

- `smoke native` runs `bin/smoke_probe --shot <path> --shot-frame 10`, checks
  the probe markers, a zero exit code, and the four-color frame. It needs a
  visible window and a GL or D3D11 context. On Linux CI it runs under
  `xvfb-run`. macOS CI compiles the probe but skips this run because the runner
  cannot create an OpenGL context; run `make check-native` from a Mac desktop.
- `smoke web` serves `bin/web` on `127.0.0.1` and loads it in headless Chromium.
  It checks the WebGL canvas and the four-color frame. Set `CHROME_BIN` or pass
  `--chrome` when the browser is not on `PATH` or in a standard install path.
- `smoke android` installs `bin/android/smoke_probe.apk`, waits for markers and
  a rendered frame, sends a tap and Back, pauses and resumes the app, checks a
  clean quit and debug-build leaks, and stops the app at the end. Set `ADB`,
  `ANDROID_PACKAGE`, and `ANDROID_TIMEOUT` to override the defaults.

The tool's tests cover command parsing, PNG color checks, the HTTP server, and
Android log parsing. `make test-tools` builds and runs them.

## Screenshots

`make screenshot GAME=my_game` runs the game in a visible window, captures after
`SCREENSHOT_FRAME` frames, writes `shots/my_game.png`, and exits. Set
`SHOT_PATH` and `SCREENSHOT_FRAME` to change the path and frame.

`make shots` captures every example and builds `shots/examples/contact.png`.
`make shots-ui` captures the debug, settings, and paused panels. The images stay
under `shots/`, which git ignores.

The game reads `--shot <path>` and `--shot-frame <n>`, so the same capture works
without Make. The starter template includes this code.

A screenshot needs a real GL context. `make headless` uses the nil renderer and
cannot capture pixels. Offscreen capture with no visible window is still open in
`docs/plans/backlog.md`.

## Scripted play and trace

`make play SCENARIO=trials_finish` runs an example scene from a JSON scenario
with no window. It writes a JSONL trace and checks the scenario's `expect`
block. `make check-play` runs every scenario.

A scenario names the scene, seed, frame limit, key steps, and expected result:

```json
{
  "scene": "Trials",
  "seed": 1,
  "frames": 600,
  "steps": [{ "frame": 0, "held": ["W"] }],
  "expect": { "final": { "finished": true } }
}
```

- `held` stays down until the next step changes it.
- `pressed` and `released` apply to one frame. Use `pressed` for an action that
  reacts to a key-down event, such as pause.
- `--script <path>` supplies steps without a scene.
- `--frames`, `--seed`, `--trace`, and `--fixed-delta` override the file.

A scripted run uses a fixed frame time, so it advances the same way on a fast
and a slow machine. The trace is deterministic for one build on one machine.
Keep trace checks out of the default gate; they are a review tool.

`expect` supports `final` on the last frame, `min` and `max` on every frame, and
`reached` when any frame must reach a value. Traces go to `shots/traces/`.

## The gate

```sh
make gate
make fmt
```

`make gate` runs `make check`, `make check-fmt`, `make test`,
`make test-game`, `make check-assets`, `make check-tracks`,
`make check-dist`, and `make check-game`.
`make check` vets the game, integration tests, audio decode tests, API index,
template, shared smoke probe, and tool programs. `make test` runs the engine
unit tests, the integration tests, the audio decode test, and the tool package
tests.
`make check-fmt` reports a file that needs formatting.
`make fmt` rewrites the source and must leave no diff.

## CI

`.github/workflows/gate.yml` runs `make ci` on Linux, macOS, and Windows for
every pull request and every push to `main`.

| Job | Runs |
|---|---|
| Linux | `xvfb-run ... make ci`: the full gate, the native and web smoke probes, the examples build, and a headless run |
| macOS | `make ci CI_NATIVE_SMOKE=0`: the full gate, the web smoke probe, the native probe build, the native build, and a headless run |
| Windows | `make ci` under MSYS2 UCRT64: the full gate, the native and web smoke probes, the native build, and a headless run |
| Android | `make android GAME=smoke_probe ANDROID_ARGS=-debug` builds the probe APK for `x86_64`, then an API 30 ATD emulator runs `make check-android` |

The macOS job installs `ffmpeg-full`, which includes the `libvorbis` encoder.
The base Homebrew `ffmpeg` does not.

The Linux job installs `xvfb` and `libgl1-mesa-dri`, then runs `make ci` under
`xvfb-run`. The macOS runner cannot create an OpenGL context, so its job sets
`CI_NATIVE_SMOKE=0` to compile the probe without opening a window.

The Android job installs the SDK with `tools/setup-android.sh --yes`. It builds
the shared probe APK in debug mode, then the emulator step runs
`make check-android`. The tool checks APK asset reads, saves under app storage,
audio clip loading, touch, Back pausing the app and then quitting it, the color
pattern, pause and resume, clean shutdown, and leaked allocations in the
debug build. The probe is in `game/smoke_probe/` and `make check` compiles it
on the host.

`make check-web` builds the probe for `bin/web` and runs `bin/smoke web`. The
tool serves the build on localhost, loads it in headless Chromium, and checks
the WebGL canvas and color pattern. It needs Chrome or Chromium. Set `CHROME_BIN`
to use a specific browser; Windows standard install paths are searched
directly.

Each platform job uploads `bin/smoke-native-failure.png` and
`bin/smoke-web-failure.png` when the job fails. The Android job uploads
`bin/smoke-android-failure.png`.

The workflow uses no repository secrets and sets `permissions: contents: read`.
Checkout runs with `persist-credentials: false`, so the token is not left in the
working tree for build scripts to read. Actions are pinned to full commit SHAs,
and Dependabot updates those pins. `.github/CODEOWNERS` requires a maintainer
review of workflow changes. Keep the `pull_request` trigger; `pull_request_target`
gives PR code a write token.

## Leaks

`make check-leaks` builds a debug demo, runs it for five seconds, sends SIGINT,
and reports memory that the tracking allocator still owns. It needs a display
and an audio device, so it is not part of `make check`.

Use it after a change to resource lifetime: textures, shaders, fonts, audio
clips, streams, and arena-backed data.

## What still needs a device

Runtime smoke covers the real window, GL or D3D11 renderer, frame loop, asset
and audio clip loading, saves, and clean shutdown on desktop. Android also
covers touch and Back. Texture render targets, shaders outside the fake,
audible output, gamepad input, the SDL3 wrapper, an arm64 device, and native
smoke on a Mac desktop session still need manual checks with `make run`,
`make check-native`, and `make SDL3=1 run`. Integration tests reach
`window_get_scale`, `window_set_mode`, and the screen size getters through the
nil platform. `setup_fake_k2` sets the fake window scale, so a test can run at
scale 2. Other window calls are no-ops.
