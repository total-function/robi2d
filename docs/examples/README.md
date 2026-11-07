# Examples app

`game/examples` is one app with a launcher, one scene per example, and a small
shared shell. The examples double as API tests: each slice uses public engine
API only.

## Run

```sh
make run
make run TARGET=web
make test-game
make screenshot
```

These targets default to `GAME=examples`. The web build embeds the asset pack
and opens the launcher. The game arguments below apply to desktop builds.

`game/examples` is not the starter template. Use `make new GAME=my_game` when
you want a new game.

The build accepts these process arguments:

| Argument | Effect |
|---|---|
| `--example <Enum_Name>` | Opens one scene, for example `Bullet_Heaven` |
| `--debug` | Starts with the debug overlay open |
| `--paused` | Starts a game scene paused |
| `--settings` | Starts with the settings panel open |
| `--sprites <n>` | Starts bunnymark with `n` sprites |
| `--shot <path> --shot-frame <n>` | Saves one screenshot, from the engine |
| `--save-dir <path>` | Overrides the save root for this run |

Screenshots and save-root overrides are desktop-only. Web saves use
localStorage, and web screenshots return false.

```sh
./bin/examples --example Bullet_Heaven --debug \
  --shot shots/examples_bullet_heaven.png --shot-frame 700
```

## Shell

- **Launcher**: one button per example. Wave 2 and 3 examples open a placeholder
  that says which wave will replace it.
- **Pause**: `P` or `Escape` on a game scene. The pause panel has Resume,
  Settings, Launcher, and Quit. A paused frame skips scene update and fixed
  update.
- **Debug overlay**: `F3`. It shows the scene, frame time, fps, batch draw calls,
  batch vertices, and the counts the scene reports.
- **Settings**: audio volumes, mute, fullscreen, debug overlay, and the Pause and
  Debug bindings. The panel saves on exit and loads on start.
- **Save file**: `.saves/examples/settings.json` by default. The format is the
  engine's versioned JSON envelope at version 1. Set `ROBI2D_SAVE_ROOT` or pass
  `--save-dir` to move the save root.

The shell owns pause, settings, debug, and switching scenes. It owns no example
rules. The shell files stay under about 800 lines.

## Gate

The wave 1 gate is:

```sh
make check GAME=examples
make test
make fmt
make SDL3=1 check GAME=examples
make test-game GAME=examples
make headless GAME=examples
make check-assets
```

The test checks that every `Example_Id` has a registered scene with a full set
of callbacks.

## Assets

The pack is in `assets/examples/`. It has one shared palette, UI icons, a badge,
a 1280x720 arena background, six sound effects, nine procedural music loops, a
bullet heaven atlas, a trials tire, and a bunnymark sprite.

Every scene has its own track: the launcher and all eight example ids. The shell
stops the previous track when the scene changes.

```sh
make assets        # regenerate the pack, then validate it
make check-assets  # validate the checked-in pack
```

Every scene falls back to shapes or no audio when the pack is missing. See
`docs/examples/asset_lessons.md` for the workflow result, metrics, and gaps.

## Pages

- [Bullet heaven](bullet_heaven.md)
- [Auto chess](auto_chess.md)
- [Trials physics](trials.md)
- [Bunnymark](bunnymark.md)
