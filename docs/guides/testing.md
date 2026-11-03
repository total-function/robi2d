# Testing

Robi2D has three test levels. Pick the lowest one that proves the behavior.

| Level | Runs | Needs a device | Command |
|---|---|---|---|
| Unit | Pure procs and state | No | `make test-unit` |
| Integration | Engine drawing and input through a fake backend | No | `make test-integration` |
| Game | Your game package | No, for pure logic | `make test-game GAME=my_game` |
| Headless smoke | The full frame loop | No | `make headless GAME=my_game` |

## Engine tests

`engine/` has one `*_test.odin` file beside each module. They run in
`package engine`, so they can call private helpers. Tests use `@(test)` and
`core:testing`. A test names the behavior and uses the Given, When, Then shape:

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
device. The platform backend cannot be faked this way.

Run both with `make test`. Run one suite with `make test-unit` or
`make test-integration`.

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

`make headless` builds the game with a null platform and the nil render and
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

The game reads `--shot <path>` and `--shot-frame <n>`, so the same capture works
without Make. The minimal template includes this code.

A screenshot needs a real GL context. `make headless` uses the nil renderer and
cannot capture pixels. Offscreen capture with no visible window is still open in
`docs/plans/backlog.md`.

## Leaks

`make check-leaks` builds a debug demo, runs it for five seconds, sends SIGINT,
and reports memory that the tracking allocator still owns. It needs a display
and an audio device, so it is not part of `make check`.

Use it after a change to resource lifetime: textures, shaders, fonts, audio
clips, streams, and arena-backed data.

## The gate

```sh
make check
make test
make fmt
```

`make check` vets the game, integration tests, API index, and template.
`make fmt` must leave no diff.

## What still needs a device

These modules have no automated coverage beyond the fake backend: `window`,
`screen`, `texture`, `render_texture`, `shader` outside the fake, audio playback,
`mouse`, `keyboard`, and `gamepad`. Check them by hand with `make run` and
`make SDL3=1 run`.
