# Asset workflow lessons

Short record of the milestone 5 pilot in `game/examples`. The pack is small on
purpose. The point was to test the workflow, not to make final art.

## What worked

- **Scripts for exact pixels.** A Python stdlib canvas and PNG writer produced
  every sprite, tile, palette file, and descriptor. The first sprite sheet was
  usable without a redraw.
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
  including the OGG after the serial normalization.

## Metrics

| Measure | Result |
|---|---|
| Time to first usable asset | one generator run, about 4 seconds |
| Asset generation retries | 1 (missing output directory) |
| Image generation attempts | 1, 0 usable (insufficient account funds) |
| Manual art fixes | 2 (bunny head shape, 5-slot sheet width) |
| Files failing the first validator run | 0 |
| Gate failures caused by asset data | 0 |
| Validation time | about 1.4 s for 16 files |
| Repro check | all files byte-identical after a second `make assets` |
| Parallel conflicts | none, one agent owned the pack |

## Gaps

- **Image generation was unavailable.** The account had insufficient funds.
  The procedural background was good enough, and the prompt is recorded in
  `assets/examples/README.md` for a retry. A workflow that depends on generated
  art must have a script fallback.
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

1. Retry the background prompt when image generation is funded, and compare it
   with the procedural version.
2. Add the shared pack to auto chess and trials only when it replaces a shape
   the player already needs.
3. Keep the pack to the shared palette and one atlas per example.
