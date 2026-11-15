# Examples asset pack

Small, original assets for `game/examples`. `bin/assetc` generates this pack
from the text sources in `assets/examples/source/`. The pack tests the build,
check, atlas, audio, screenshot, and review workflow. It is not final art.

All art is procedural. No image generation model is used. The music renders
sampled presets from FluidR3_GM, an MIT-licensed SoundFont.

## Layout

```text
assets/examples/pack/
  README.md                     # kept by the build
  manifest.json
  palette.json
  sprites/
    atlas.png + atlas.json      # icons, badge, hero, bullet sprites, tire
    menu_background.png         # 1280x720 arena
    bunny.png                   # standalone output image
    hero.rig.json               # compiled rig
  audio/
    sfx/                        # click, pickup, hit, explosion, build, error
    music/
      launcher.ogg
      bullet_heaven.ogg
      auto_chess.ogg
      trials.ogg
      factory.ogg
      rts.ogg
      colony.ogg
      four_x.ogg
      bunnymark.ogg
```

Do not edit this tree. Change `assets/examples/source/` and run `make assets`.
Both media types use the same shape: sprites in `sprites/`, sound in
`audio/sfx/` and `audio/music/`. The file name names the scene, so there is no
per-scene folder and no file called `music.ogg`.

`sprites/atlas.png` holds the eight 16x16 UI icons, the 48x48 badge, the six
smooth hero parts, the five bullet heaven sprites, and the 32x32 trials tire.
`sprites/bunny.png` is a standalone output image. `sprites/hero.rig.json` is the
compiled rig.

## Build and check

```sh
make assets             # build this pack from assets/examples/source, then check it
make check-assets       # check the checked-in pack only
make check-assets-repro # build into a temp dir and diff the pack
make check-tracks       # check every .song.json source
make preview            # write review images under shots/assets
```

The font is a system package: `soundfont-fluid` on Arch, or
`fluid-soundfont-gm` on Debian. Set `SOUNDFONT=<path>` or
`ROBI2D_SOUNDFONT=<path>` to use another file.

`make assets` builds and checks a temp pack, then replaces this directory. A
failed build or check leaves the old pack in place. The pack is reproducible on
one machine with the same `assetc` binary and the same `ffmpeg`/libvorbis
version. The build writes the manifest from the same data that draws the art and
renders the audio, so image size and audio duration cannot drift from the files.
The build writes the fixed peak range `[0.5, 0.8]` and fixed tolerances, so they
are not hand-set per asset. Alpha flags and color limits come from the rendered
PNG. The music needs the font: `make assets` stops with an install hint when
the file is absent.

`make check-assets-repro` builds into a temporary directory with
`--root assets/examples/pack`, runs the check, and diffs every file except
`README.md` and `report.json`. It fails when a committed file does not match the
source.

`make preview` writes `shots/assets/sprites.png`, `preview.json`,
`hero_poses.png`, `hero_wave_strip.png`, `audio/<track>.wave.png` and
`.spec.png`, and `tracks/<track>.wave.png` and `.piano.png`. The sheet runs
left to right, top to bottom over every image. A palette strip sits below the
grid. `preview.json` records the atlas pivot for each tile. The rig images show
five poses and twelve frames of each animation. The track views come from
`bin/trackc` and show the song waveform and its notes. `shots/` is ignored by
git, so the review images never enter a commit.

`bin/assetc check` verifies:

- every manifest entry exists, and every pack file is listed;
- PNG size, alpha, and visible palette size;
- WAV sample rate, channels, duration, and peak;
- OGG sample rate, channels, duration, and peak;
- OGG decoded peak with `ffmpeg` when it is present;
- atlas JSON parses, tile names are unique, and tile rects fit the image;
- the palette has unique colors and at most 32 entries;
- the atlas side, pack size, web `#load` size, music duration, and SFX duration
  budgets;
- the sha256 of every listed file.

The source schemas for editors are in `docs/schemas/`. The build, check,
preview, and repair loop is in `docs/guides/asset_workflow.md`.

`ffmpeg` is the only external asset binary. The check prints a warning and skips
only the OGG peak check when `ffmpeg` is missing. The build needs no Python,
ImageMagick, or `ffprobe`.

The build preserves this `README.md`. Edit the checked-in file and the next
build keeps it. If it is deleted, restore it from git. There is no source copy.
`report.json` is a local build log, and git ignores it.

## Palette

`palette.json` at the pack root is the single palette. The build copies it from
`assets/examples/source/palette.json` and draws from the same colors, so an
asset cannot use an unlisted color. Sprites use transparency plus at most 16
palette colors.

## Style

- 16x16 sprites, hard pixels, no anti-aliasing.
- Smooth vector art for the hero parts.
- Transparent PNG for sprites.
- Nearest-neighbor filtering at load time; linear filtering for the hero atlas.
- The badge is a 48x48 atlas tile with an 8 px border.
- 22.05 kHz mono 16-bit WAV for effects, under 0.5 s.
- 10 to 16 s OGG loops at 44.1 kHz stereo, rendered from SF2 presets through
  `.song.json` tracker sources. There are nine tracks for fifteen scenes.

## Music

| Scene | Track | Tempo | Length |
|---|---|---|---|
| Launcher | `audio/music/launcher.ogg` | 90 BPM | 10.7 s |
| Bullet heaven | `audio/music/bullet_heaven.ogg` | 150 BPM | 12.8 s |
| Auto chess | `audio/music/auto_chess.ogg` | 120 BPM | 16.0 s |
| Trials physics | `audio/music/trials.ogg` | 128 BPM | 15.0 s |
| Factory | `audio/music/factory.ogg` | 120 BPM | 16.0 s |
| RTS | `audio/music/rts.ogg` | 104 BPM | 13.8 s |
| Colony sim | `audio/music/colony.ogg` | 72 BPM | 13.3 s |
| 4X | `audio/music/four_x.ogg` | 96 BPM | 10.0 s |
| Bunnymark | `audio/music/bunnymark.ogg` | 160 BPM | 12.0 s |

The programs below are General MIDI presets from FluidR3_GM. Bank 0 holds the
melodic presets, and bank 128 program 0 is the drum kit.

| Track | Channels |
|---|---|
| Launcher | 0:94 Halo Pad, 0:90 Polysynth, 0:38 Synth Bass 1, 0:9 Glockenspiel |
| Bullet heaven | 0:38 Synth Bass 1, 0:81 Saw Wave, 0:80 Square Lead, 128:0 Standard drums |
| Auto chess | 0:45 Pizzicato Section, 0:46 Harp, 0:38 Synth Bass 1 |
| Trials physics | 0:34 Picked Bass, 0:29 Overdrive Guitar, 0:18 Rock Organ, 128:0 Standard drums |
| Factory | 0:38 Synth Bass 1, 0:81 Saw Wave, 0:94 Halo Pad, 128:0 Standard drums |
| RTS | 0:38 Synth Bass 1, 0:48 Strings, 0:94 Halo Pad, 128:0 Standard drums |
| Colony sim | 0:73 Flute, 0:46 Harp, 0:38 Synth Bass 1 |
| 4X | 0:61 Brass Section, 0:60 French Horns, 0:47 Timpani, 128:0 Standard drums |
| Bunnymark | 0:80 Square Lead, 0:81 Saw Wave, 0:38 Synth Bass 1, 0:81 Saw Wave, 128:0 Standard drums |

The Wave 4 scenes (Platformer, Physics puzzle, Tower defense, Roguelike, and
Stealth) and Skeleton demo reuse `audio/music/launcher.ogg`.
The shell starts the track for the current scene and stops the previous one.
Each track is a tracker source in `assets/examples/source/audio/music/`. The
source holds the tempo, channels, instruments, orders, and pattern rows.
`bin/trackc` renders it at 44.1 kHz stereo, and `assetc build` writes the OGG
through `ffmpeg`. The format and the commands are in `docs/guides/music.md`.

## SoundFont

The nine tracks render from FluidR3_GM, a General MIDI SoundFont.

| Field | Value |
|---|---|
| Name | `FluidR3_GM.sf2` |
| Version | Fluid R3, from the `fluid-soundfont` 3.1 source package |
| Package | Arch: `soundfont-fluid`; Debian: `fluid-soundfont-gm` |
| SHA-256 | `74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0` |
| License | MIT, by Frank Wen |

Install the system package. The font is not part of this pack and not in git.
`manifest.json` records the same name, hash, and license in its `soundfont`
object. Every song keeps an oscillator fallback, so a pack can be built with
`--fallback-osc` when the font is missing.

## Provenance

| Asset | Tool | Source | Date |
|---|---|---|---|
| `palette.json` | Odin `assetc` | `assets/examples/source/palette.json` | 2026-11-12 |
| `sprites/atlas.png` | Odin `assetc` | `sprites/ui.vec.json`, `sprites/hero.vec.json`, `sprites/bullet_heaven.vec.json`, `sprites/trials.vec.json` | 2026-11-12 |
| `sprites/menu_background.png` | Odin `assetc` | `sprites/menu_background.vec.json` | 2026-11-12 |
| `sprites/bunny.png` | Odin `assetc` | `sprites/bunny.vec.json` | 2026-11-12 |
| `sprites/hero.rig.json` | Odin `assetc` | `sprites/hero.rig.json` | 2026-11-12 |
| `audio/sfx/*.wav` | Odin `assetc` synth | `audio/audio.json` | 2026-11-12 |
| `audio/music/launcher.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/launcher.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/bullet_heaven.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/bullet_heaven.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/auto_chess.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/auto_chess.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/trials.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/trials.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/factory.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/factory.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/rts.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/rts.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/colony.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/colony.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/four_x.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/four_x.song.json` + FluidR3_GM | 2026-11-14 |
| `audio/music/bunnymark.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/music/bunnymark.song.json` + FluidR3_GM | 2026-11-14 |
| `manifest.json` | Odin `assetc` | `assets/examples/source/pack.json` | 2026-11-12 |

The OGG stream serial is normalized to `0x524F4249` after encoding, because
ffmpeg picks a random serial on every run. The serial and corrected CRCs are not
enough to make the bytes identical across `ffmpeg` or libvorbis versions. The
OGG bytes depend on the encoder version.

All pack art is original. The music is rendered from FluidR3_GM, which is MIT
licensed; the sources are the tracker files in
`assets/examples/source/audio/music/`.

## Controls that load the pack

- Launcher: logo icon, click sound, launcher loop.
- Bullet heaven: shared atlas sprites, shared background, pickup, hit,
  explosion, and click sounds, own loop.
- Auto chess: own loop.
- Trials: tire tile from the shared atlas, click sounds, own loop.
- Bunnymark: `sprites/bunny.png`, own loop.
- Skeleton demo: `sprites/atlas.png` and `sprites/hero.rig.json`, launcher loop.
- Settings panel: badge tile from the shared atlas.

Every scene falls back to its shape drawing when the pack or GPU is missing, so
`make headless` and a copy without assets still run.
