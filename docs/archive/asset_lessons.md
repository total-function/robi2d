# Asset workflow lessons

Status: archived M5 pilot record. M3 replaced the Python tools with the Odin
`assetc` pipeline, and M6 added the schemas, recipes, and workflow guide. The
current commands and the repair loop are in
`docs/guides/asset_workflow.md`. Python and ImageMagick are no longer
dependencies. The observations below describe the pilot.

Short record of the milestone 5 pilot in `game/examples`. The pack is small on
purpose. The point was to test the workflow, not to make final art.

## What worked

- **Scripts for exact pixels.** A Python stdlib canvas and PNG writer produced
  every sprite, tile, palette file, and descriptor. The first sprite sheet was
  usable without a redraw. M3 replaced this with the Odin `assetc` tools.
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
- **Per-scene music.** Nine `.song.json` tracker sources share one renderer but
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

- **No audio preview.** Resolved: `make preview` writes a waveform and a
  spectrogram per track. The agent still cannot listen, so a human must judge
  the mix. Validation covers duration, sample rate, channels, and peak level.
- **No visual diff.** Resolved: `make preview` writes a contact sheet with every
  sprite and a palette strip. Small art is scaled up with nearest-neighbor and
  drawn over a checkerboard, so transparency is visible.
- **No repro gate.** Resolved: `make check-assets-repro` regenerates the pack in
  a temp directory and fails when the committed bytes differ from the generator.
- **No sprite slicer.** The generator writes atlas descriptors directly. A tool
  that slices an existing sheet and emits descriptors would help outside this
  pilot.
- **Palette check needed ImageMagick in the pilot.** The Odin check reads PNG
  pixels directly, so it no longer needs ImageMagick. It uses `ffmpeg` only for
  the OGG peak check, which is a separate warning when `ffmpeg` is absent.
- **OGG determinism needed a fix.** ffmpeg writes a random stream serial. The
  generator rewrites the serial and the page CRCs so the checked-in file is
  reproducible.

## Next asset work

1. Add the shared pack to a wave 2 example only when it replaces a shape the
   player already needs.
2. Keep the pack to the shared palette, one atlas per example, and one loop per
   scene.
3. Run `make preview` before the next asset pass, and `make check-assets-repro`
   when a generator change lands.
