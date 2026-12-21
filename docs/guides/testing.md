# Testing

Robi2D has four test levels. Pick the lowest one that proves the behavior.

| Level | Runs | Needs a device | Command |
|---|---|---|---|
| Unit | Pure procs and state | No | `make test-unit` |
| Integration | Drawing and input through a fake backend, window and screen through the nil platform | No | `make test-integration` |
| Game | Your game package | No, for pure logic | `make test-game GAME=my_game` |
| Headless smoke | The full frame loop | No | `make headless GAME=my_game` |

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
template, and tool programs. `make test` runs the engine unit tests, the
integration tests, the audio decode test, and the tool package tests.
`make check-fmt` reports a file that needs formatting.
`make fmt` rewrites the source and must leave no diff.

## CI

`.github/workflows/gate.yml` runs `make ci` on Linux, macOS, and Windows for
every pull request and every push to `main`.

| Job | Runs |
|---|---|
| Linux | `make ci`: the full gate, the native build, a headless run, and the web build in headless Chromium |
| macOS | `make ci`: the full gate, the native build, a headless run, and the web build in headless Chromium |
| Windows | `make ci` under MSYS2 UCRT64: the full gate, the native build, a headless run, and the web check |
| Android | `make android` builds the examples APK for `x86_64`, then an API 30 ATD emulator installs it, renders it, pauses and resumes it, and presses Back |

The macOS job installs `ffmpeg-full`, which includes the `libvorbis` encoder.
The base Homebrew `ffmpeg` does not.

The Android job installs the SDK with `tools/setup-android.sh --yes`. The
emulator step runs `tools/check-android-smoke.sh`, which checks the rendered
frame with `ffmpeg` and fails on `FATAL EXCEPTION`, `Fatal signal`, or an ANR in
`adb logcat`. The examples opt into `engine.Back_Button_Mode.Escape`, so Back
must pause the app instead of ending it.

The step also runs `tools/check-android-probe.sh`. The probe app checks APK
asset reads, saves under app storage, audio clip loading, touch, both Back
modes, the rendered color pattern, clean shutdown, and leaked allocations in a
debug build. The probe is in `game/android_probe/` and `make check` compiles it
on the host.

`make check-web` builds `bin/web` and runs `tools/check-web-smoke.sh`. The
script serves the build on localhost, loads it in headless Chromium, and checks
the WebGL canvas and a rendered frame. It needs `python3` or `python`, Chrome or
Chromium, and `ffmpeg`. Set `CHROME_BIN` to use a specific browser. On Windows,
the script finds Chrome in Program Files and converts the browser file
arguments with `cygpath`.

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

These modules have no automated coverage beyond the fake backend: `texture`,
`render_texture`, `shader` outside the fake, audio playback, `mouse`, `keyboard`,
and `gamepad`. Check them by hand with `make run` and `make SDL3=1 run`.
Integration tests reach `window_get_scale`, `window_set_mode`, and the screen
size getters through the nil platform. `setup_fake_k2` sets the fake window
scale, so a test can run at scale 2. Other window calls are no-ops.
