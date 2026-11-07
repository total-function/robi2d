# Asset workflow lessons

Short record of the milestone 5 pilot in `game/examples`. The pack is small on
purpose. The point was to test the workflow, not to make final art.

## What worked

- **Scripts for exact pixels.** A Python stdlib canvas and PNG writer produced
  every sprite, tile, palette file, and descriptor. The first sprite sheet was
  usable without a redraw.
- **No image generation.** The pack is fully procedural, so it has no account,
  network, or model dependency. A prompt cannot drift and a rerun is exact.
- **ImageMagick as the inspector.** `identify` and `histogram:info` checked
  size, alpha, and visible color count without Pillow or numpy.
- **One palette source.** The generator writes `palette.json` and draws from the
  same constants. No asset can use an unlisted color.
- **Manifest plus walk.** The validator compares the manifest to every file on
  disk in both directions, so a new file cannot be forgotten and a stale entry
  cannot survive.
- **Fallbacks.** Every scene keeps its shape path. `make headless` and a copy
  without the pack still run.
- **Byte reproducibility.** `make assets` twice produces identical files,
  including every OGG after the serial normalization.
- **Per-scene music.** Nine procedural loops share one synthesis function but
  use different tempos, chord progressions, and timbres.

## Metrics

| Measure | Result |
|---|---|
| Time to first usable asset | one generator run, under 5 seconds |
| Asset generation retries | 1 (missing output directory) |
| Image generation attempts | 0 |
| Manual art fixes | 3 (bunny head shape, 5-slot sheet width, tire ring) |
| Files failing the first validator run | 0 |
| Gate failures caused by asset data | 0 |
| Validation time | about 3 s for 26 files |
| Repro check | all files byte-identical after a second `make assets` |
| Parallel conflicts | none, one agent owned the pack |

## Gaps

- **No audio preview.** The agent cannot listen. Validation covers duration,
  sample rate, channels, and peak level only. A human still has to hear the
  pack. An audio preview tool or a spectrogram check would narrow the gap.
- **No visual diff.** Screenshots are reviewed by eye. A per-asset contact
  sheet would make a reviewer pass faster and more consistent.
- **No sprite slicer.** The generator writes atlas descriptors directly. A tool
  that slices an existing sheet and emits descriptors would help outside this
  pilot.
- **Palette check depends on ImageMagick.** It works here, but it is an external
  dependency. The validator is a separate target so `make check` stays light.
- **OGG determinism needed a fix.** ffmpeg writes a random stream serial. The
  generator rewrites the serial and the page CRCs so the checked-in file is
  reproducible.

## Next asset work

1. Add the shared pack to a wave 2 example only when it replaces a shape the
   player already needs.
2. Keep the pack to the shared palette, one atlas per example, and one loop per
   scene.
3. Add a contact sheet and a waveform preview before the next asset pass.
