# Examples asset pack

Small, original assets for `game/examples`. The pack tests the generator,
validator, atlas, audio, screenshot, and review workflow. It is not final art.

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
    music/menu_loop.ogg          # 8 second loop
  bullet_heaven/
    atlas.png + atlas.json       # player, enemy, shot, gem, particle
  bunnymark/
    bunny.png
```

## Build and check

```sh
make assets        # regenerate every procedural file, then validate
make check-assets  # validate the checked-in pack only
```

`make assets` is deterministic. The same script, Python version, ImageMagick,
and ffmpeg produce the same bytes. `tools/assets/validate_assets.py` checks:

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
- 8 s OGG loop at 22.05 kHz mono.

## Provenance

| Asset | Tool | Source | Date |
|---|---|---|---|
| `shared/palette.json` | Python stdlib | `tools/assets/generate_assets.py` | 2026-11-07 |
| `shared/atlas.png` | Python stdlib | same script | 2026-11-07 |
| `shared/ui.png` | Python stdlib | same script | 2026-11-07 |
| `shared/menu_background.png` | Python stdlib | same script | 2026-11-07 |
| `shared/sfx/*.wav` | Python stdlib synth | same script | 2026-11-07 |
| `shared/music/menu_loop.ogg` | Python synth + ffmpeg libvorbis | same script | 2026-11-07 |
| `bullet_heaven/atlas.png` | Python stdlib | same script | 2026-11-07 |
| `bunnymark/bunny.png` | Python stdlib | same script | 2026-11-07 |
| `manifest.json` | Python stdlib | same script | 2026-11-07 |

The OGG stream serial is normalized to `0x524F4249` after encoding, because
ffmpeg picks a random serial on every run.

### Image generation attempt

The plan asks the workflow to use the image generation tool where it adds
value. The background was attempted on 2026-11-07 with the OpenCode image tool
(`gpt-image-2.5-sunburst`) and this prompt:

> Pixel art game menu background, 16:9. A dark abstract arena floor seen from
> above: deep navy and slate stone tiles, subtle grid lines, muted cyan energy
> seams and a few dim yellow light accents. Symmetrical layout with an open,
> uncluttered area in the center for a UI panel. Limited muted palette: navy,
> slate, stone, ash, cyan, yellow. Chunky low-resolution pixels, no
> anti-aliasing, no text, no characters, no logos, no interface elements.

The request failed with `Insufficient account funds`. No generated pixels were
used. The committed background is procedural and reproducible with
`make assets`. The prompt is kept so the step can be retried when funds are
available.

All pack art and audio is original. Use the project license in `license/`.

## Controls that load the pack

- Launcher: arena background, logo icon, click sound, menu loop.
- Bullet heaven: sprite atlas, shared background, pickup, hit, explosion, and
  click sounds.
- Bunnymark: `bunny.png`.
- Settings panel: `shared/ui.png` badge.

Every scene falls back to its shape drawing when the pack or GPU is missing, so
`make headless` and a copy without assets still run.
