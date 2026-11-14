# Examples asset pack

Small, original assets for `game/examples`. `bin/assetc` generates this pack
from the text sources in `assets/src/examples/`. The pack tests the build,
check, atlas, audio, screenshot, and review workflow. It is not final art.

All art is procedural. No image generation model is used. The music renders
sampled presets from FluidR3_GM, an MIT-licensed SoundFont.

## Layout

```text
assets/examples/
  README.md                     # kept by the build
  manifest.json
  palette.json
  shared/
    atlas.png + atlas.json      # icons, badge, hero, bullet sprites, tire
    menu_background.png         # 1280x720 arena
    sfx/                        # click, pickup, hit, explosion, build, error
    music/
      launcher.ogg
  demo/
    hero.rig.json               # compiled rig
  bullet_heaven/
    music.ogg
  auto_chess/
    music.ogg
  trials/
    music.ogg
  factory/
    music.ogg
  rts/
    music.ogg
  colony/
    music.ogg
  four_x/
    music.ogg
  bunnymark/
    bunny.png                   # standalone output image
    music.ogg
```

`shared/atlas.png` holds the eight 16x16 UI icons, the 48x48 badge, the six
smooth hero parts, the five bullet heaven sprites, and the 32x32 trials tire.
`bunnymark/bunny.png` is a standalone output image. `demo/hero.rig.json` is the
compiled rig.

## Build and check

```sh
make soundfonts         # fetch FluidR3_GM into .tools/soundfonts
make assets             # build this pack from assets/src/examples, then check it
make check-assets       # check the checked-in pack only
make check-assets-repro # build into a temp dir and diff the pack
make check-tracks       # check every .song.json source
make preview            # write review images under shots/assets
```

`make assets` builds and checks a temp pack, then replaces this directory. A
failed build or check leaves the old pack in place. The pack is reproducible on
one machine with the same `assetc` binary and the same `ffmpeg`/libvorbis
version. The build writes the manifest from the same data that draws the art and
renders the audio, so image size and audio duration cannot drift from the files.
The build writes the fixed peak range `[0.5, 0.8]` and fixed tolerances, so they
are not hand-set per asset. Alpha flags and color limits come from the rendered
PNG. The music needs the font: `make assets` stops with
`soundfont missing: run make soundfonts` when the file is absent.

`make check-assets-repro` builds into a temporary directory with
`--root assets/examples`, runs the check, and diffs every file except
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
`assets/src/examples/palette.json` and draws from the same colors, so an asset
cannot use an unlisted color. Sprites use transparency plus at most 16 palette
colors.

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
| Launcher | `shared/music/launcher.ogg` | 90 BPM | 10.7 s |
| Bullet heaven | `bullet_heaven/music.ogg` | 150 BPM | 12.8 s |
| Auto chess | `auto_chess/music.ogg` | 120 BPM | 16.0 s |
| Trials physics | `trials/music.ogg` | 128 BPM | 15.0 s |
| Factory | `factory/music.ogg` | 120 BPM | 16.0 s |
| RTS | `rts/music.ogg` | 104 BPM | 13.8 s |
| Colony sim | `colony/music.ogg` | 72 BPM | 13.3 s |
| 4X | `four_x/music.ogg` | 96 BPM | 10.0 s |
| Bunnymark | `bunnymark/music.ogg` | 160 BPM | 12.0 s |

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
Stealth) and Skeleton demo reuse `shared/music/launcher.ogg`.
The shell starts the track for the current scene and stops the previous one.
Each track is a tracker source in `assets/src/examples/audio/songs/`. The source
holds the tempo, channels, instruments, orders, and pattern rows. `bin/trackc`
renders it at 44.1 kHz stereo, and `assetc build` writes the OGG through
`ffmpeg`. The format and the commands are in `docs/guides/music.md`.

## SoundFont

The nine tracks render from FluidR3_GM, a General MIDI SoundFont.

| Field | Value |
|---|---|
| Name | `FluidR3_GM.sf2` |
| Version | Fluid R3, from the Debian `fluid-soundfont` 3.1 source package |
| Source | <https://deb.debian.org/debian/pool/main/f/fluid-soundfont/fluid-soundfont_3.1.orig.tar.gz> |
| SHA-256 | `74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0` |
| License | MIT, by Frank Wen. Text in `tools/licenses/fluid-r3-gm.txt` |
| Cache | `.tools/soundfonts/fluid-r3-gm/FluidR3_GM.sf2` |

Run `make soundfonts` to fetch the font. It is not part of this pack and not in
git. `manifest.json` records the same name, hash, and license in its
`soundfont` object. Every song keeps an oscillator fallback, so a pack can be
built with `--fallback-osc` when the font is missing.

## Provenance

| Asset | Tool | Source | Date |
|---|---|---|---|
| `palette.json` | Odin `assetc` | `assets/src/examples/palette.json` | 2026-11-12 |
| `shared/atlas.png` | Odin `assetc` | `shared/atlas.vec.json`, `demo/hero.vec.json`, `bullet_heaven/atlas.vec.json`, `trials/atlas.vec.json` | 2026-11-12 |
| `shared/menu_background.png` | Odin `assetc` | `shared/menu_background.vec.json` | 2026-11-12 |
| `bunnymark/bunny.png` | Odin `assetc` | `bunnymark/bunny.vec.json` | 2026-11-12 |
| `demo/hero.rig.json` | Odin `assetc` | `demo/hero.rig.json` | 2026-11-12 |
| `shared/sfx/*.wav` | Odin `assetc` synth | `audio/audio.json` | 2026-11-12 |
| `shared/music/launcher.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/launcher.song.json` + FluidR3_GM | 2026-11-14 |
| `bullet_heaven/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/bullet_heaven.song.json` + FluidR3_GM | 2026-11-14 |
| `auto_chess/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/auto_chess.song.json` + FluidR3_GM | 2026-11-14 |
| `trials/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/trials.song.json` + FluidR3_GM | 2026-11-14 |
| `factory/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/factory.song.json` + FluidR3_GM | 2026-11-14 |
| `rts/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/rts.song.json` + FluidR3_GM | 2026-11-14 |
| `colony/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/colony.song.json` + FluidR3_GM | 2026-11-14 |
| `four_x/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/four_x.song.json` + FluidR3_GM | 2026-11-14 |
| `bunnymark/music.ogg` | Odin `trackc`/`assetc` + `ffmpeg` libvorbis | `audio/songs/bunnymark.song.json` + FluidR3_GM | 2026-11-14 |
| `manifest.json` | Odin `assetc` | `assets/src/examples/pack.json` | 2026-11-12 |

The OGG stream serial is normalized to `0x524F4249` after encoding, because
ffmpeg picks a random serial on every run. The serial and corrected CRCs are not
enough to make the bytes identical across `ffmpeg` or libvorbis versions. The
OGG bytes depend on the encoder version.

All pack art is original. The music is rendered from FluidR3_GM, which is MIT
licensed; the sources are the tracker files in `assets/src/examples/audio/`.

## Controls that load the pack

- Launcher: logo icon, click sound, launcher loop.
- Bullet heaven: shared atlas sprites, shared background, pickup, hit,
  explosion, and click sounds, own loop.
- Auto chess: own loop.
- Trials: tire tile from the shared atlas, click sounds, own loop.
- Bunnymark: `bunny.png`, own loop.
- Skeleton demo: `shared/atlas.png` and `demo/hero.rig.json`, launcher loop.
- Settings panel: badge tile from the shared atlas.

Every scene falls back to its shape drawing when the pack or GPU is missing, so
`make headless` and a copy without assets still run.
