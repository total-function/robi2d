# Examples asset source pack

The source for `assets/examples/pack`. `bin/assetc` renders the PNG files,
compiles the rig, renders the music, synthesizes the effects, and writes the
manifest from this text. Do not edit `assets/examples/pack` by hand.

## Layout

```text
assets/examples/source/
  pack.json                   # palette, atlas, sheets, rigs, and audio
  palette.json                # the one color list
  sprites/
    ui.vec.json               # eight icons and the badge, into the atlas
    menu_background.vec.json  # one 1280x720 arena image
    hero.vec.json             # six smooth hero parts, into the atlas
    hero.rig.json             # hero bones, slots, and the wave animation
    bullet_heaven.vec.json    # player, enemy, shot, gem, and particle
    trials.vec.json           # 32x32 tire
    bunny.vec.json            # standalone bunny output image
  audio/
    audio.json                # six SFX kinds and nine music entries
    music/
      launcher.song.json      # one SF2 tracker source per music track
      factory.song.json
      ...
```

Two rules:

- Edit only this tree. `assets/examples/pack` is generated output.
- Both media types use the same shape: a type folder, then a file name that
  names the scene. Music is `audio/music/factory.ogg`, not `factory/music.ogg`.

The built pack writes `sprites/atlas.png` and `sprites/atlas.json`,
`sprites/menu_background.png`, `sprites/bunny.png`, `sprites/hero.rig.json`,
`audio/sfx/*.wav`, `audio/music/*.ogg`, `palette.json`, `manifest.json`, and
`report.json`.

## Build and check

```sh
make assets             # build assets/examples/pack from this source, then check it
make check-assets       # check the checked-in pack
make check-assets-repro # build into a temp dir and diff the pack
make check-tracks       # check every .song.json source
make preview            # write shots/assets previews
```

The font is a system package: `soundfont-fluid` on Arch, or
`fluid-soundfont-gm` on Debian. Set `SOUNDFONT=<path>` or
`ROBI2D_SOUNDFONT=<path>` to use another file. `make gate` runs
`make check-assets` and `make check-tracks`. It does not need the font: without
one, the songs render with the oscillator fallback.

The build is reproducible on one machine with the same `assetc` binary and the
same `ffmpeg`/libvorbis version. The same source then writes the same bytes,
including every OGG. The fixed OGG serial and CRCs do not make the bytes
identical across encoder versions. The check verifies PNGs, WAVs, OGG headers
and duration, OGG peaks with `ffmpeg` when it is present, atlas bounds, and
every file hash. `ffmpeg` is the only external binary in the build.

## Palette

`palette.json` holds the single palette. A shape uses `palette:name` or a hex
color. The build copies the file to the pack root, and every pixel must use one
of its colors in `pixel` mode.

## Audio

`audio/audio.json` names the six effects and the nine music entries. Each music
entry points at a `.song.json` tracker source under `audio/music/`.
`bin/trackc` renders a song at 44.1 kHz stereo, and `assetc build` writes the
OGG through `ffmpeg`. The effects are 22.05 kHz mono WAV.

Every song instrument is an SF2 preset from FluidR3_GM, an MIT-licensed General
MIDI font. A drum channel uses bank 128 program 0 and GM drum keys. Each
instrument keeps its `wave` and envelope fields as the oscillator fallback.
Install the font with the `soundfont-fluid` or `fluid-soundfont-gm` package.
The font is not committed, and the manifest records its SHA-256. The song
format, the SF2 fields, and the `trackc` commands are in
`docs/guides/music.md`.

## Generated files

`assets/examples/pack/manifest.json` records a sha256 for every checked-in file.
The build also writes `assets/examples/pack/report.json`, which is a local log
and is ignored by git. The build preserves the checked-in
`assets/examples/pack/README.md`. If it is deleted, restore it from git. There
is no source copy.
