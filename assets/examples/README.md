# Examples asset pack

Small, original assets for `game/examples`. The pack tests the generator,
validator, atlas, audio, screenshot, and review workflow. It is not final art.

All assets are procedural. No image generation model is used.

## Layout

```text
assets/examples/
  manifest.json
  shared/
    palette.json
    atlas.png + atlas.json       # eight 16x16 UI icons
    ui.png + ui.json             # one 48x48 9-slice badge
    menu_background.png          # 1280x720 arena
    sfx/                         # click, pickup, hit, explosion, build, error
    music/
      launcher.ogg
  bullet_heaven/
    atlas.png + atlas.json       # player, enemy, shot, gem, particle
    music.ogg
  auto_chess/
    music.ogg
  trials/
    atlas.png + atlas.json       # 32x32 tire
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
    bunny.png
    music.ogg
```

## Build and check

```sh
make assets             # regenerate every file, then validate
make check-assets       # validate the checked-in pack only
make check-assets-repro # regenerate into a temp dir and diff the pack
make preview            # write review images under shots/assets
```

`make assets` is deterministic. The same script, Python version, ImageMagick,
and ffmpeg produce the same bytes. The generator writes the manifest from the
same data that draws the art, so image size and audio duration cannot drift from
the files. Alpha flags, color limits, peak ranges, and tolerances stay hand-set
as expectations.

`make check-assets-repro` regenerates the pack in a temporary directory and runs
`diff` against `assets/examples`. It fails when a committed file does not match
the generator, including a pack that was not regenerated after a code change.

`make preview` writes `shots/assets/sprites.png` and one waveform and
spectrogram per music track. The sheet runs left to right, top to bottom:
shared atlas, UI badge, menu background, bullet heaven atlas, trials atlas,
bunny. A palette strip sits below the grid. `shots/` is ignored by git, so the
review images never enter a commit.

`tools/assets/validate_assets.py` checks:

- every manifest entry exists, and every pack file is listed;
- PNG size, alpha, and visible palette size;
- WAV sample rate, channels, duration, and peak;
- OGG sample rate, channels, duration, and peak;
- atlas JSON parses, tile names are unique, and tile rects fit the image;
- the shared palette has unique colors and at most 32 entries.

The validator needs `ImageMagick` and `ffprobe`. It is a separate gate target,
so `make check` still works without those tools.

## Palette

`shared/palette.json` is the single palette. The generator writes it from the
same constants that draw every pixel, so an asset cannot use an unlisted color.
Sprites use transparency plus at most 16 palette colors.

## Style

- 16x16 sprites, hard pixels, no anti-aliasing.
- Transparent PNG for sprites.
- Nearest-neighbor filtering at load time.
- 48x48 frame with an 8 px border, usable as a 9-slice.
- 22.05 kHz mono 16-bit WAV for effects, under 0.5 s.
- 10 to 16 s OGG loops at 22.05 kHz mono, one per scene.

## Music

| Scene | Track | Style |
|---|---|---|
| Launcher | `shared/music/launcher.ogg` | ambient |
| Bullet heaven | `bullet_heaven/music.ogg` | drive |
| Auto chess | `auto_chess/music.ogg` | pluck |
| Trials physics | `trials/music.ogg` | rock |
| Factory | `factory/music.ogg` | drive |
| RTS | `rts/music.ogg` | rock |
| Colony sim | `colony/music.ogg` | pastoral |
| 4X | `four_x/music.ogg` | march |
| Bunnymark | `bunnymark/music.ogg` | chip |

The shell starts the track for the current scene and stops the previous one.
Each track uses a different tempo, chord progression, and timbre.

## Provenance

| Asset | Tool | Source | Date |
|---|---|---|---|
| `shared/palette.json` | Python stdlib | `tools/assets/generate_assets.py` | 2026-11-07 |
| `shared/atlas.png` | Python stdlib | same script | 2026-11-07 |
| `shared/ui.png` | Python stdlib | same script | 2026-11-07 |
| `shared/menu_background.png` | Python stdlib | same script | 2026-11-07 |
| `shared/sfx/*.wav` | Python stdlib synth | same script | 2026-11-07 |
| `shared/music/launcher.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `bullet_heaven/atlas.png` | Python stdlib | same script | 2026-11-07 |
| `bullet_heaven/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `auto_chess/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `trials/atlas.png` | Python stdlib | same script | 2026-11-07 |
| `trials/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `bunnymark/bunny.png` | Python stdlib | same script | 2026-11-07 |
| `factory/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `rts/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `colony/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `four_x/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `bunnymark/music.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `manifest.json` | Python stdlib | same script | 2026-11-07 |

The OGG stream serial is normalized to `0x524F4249` after encoding, because
ffmpeg picks a random serial on every run.

All pack art and audio is original.

## Controls that load the pack

- Launcher: logo icon, click sound, launcher loop.
- Bullet heaven: sprite atlas, shared background, pickup, hit, explosion, and
  click sounds, own loop.
- Auto chess: own loop.
- Trials: tire sprite, click sounds, own loop.
- Bunnymark: `bunny.png`, own loop.
- Settings panel: `shared/ui.png` badge.

Every scene falls back to its shape drawing when the pack or GPU is missing, so
`make headless` and a copy without assets still run.
