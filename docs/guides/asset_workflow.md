# Asset workflow

Goal: change one asset source and land a checked pack.

Every generated file in `assets/examples/pack/` comes from text under
`assets/examples/source/`. You edit the text. The Odin tools build the pack, and
the check compares it with the manifest. This guide follows one path: build,
check, preview, and repair. `ffmpeg` is the only external asset binary.

The checked-in `README.md` is the one exception. The build preserves it, and a
human edits it in place.

## Source to pack

```text
assets/examples/source/   --make assets-->  assets/examples/pack/
assets/game_test/source/  --make assets-->  assets/game_test/pack/
```

There are two independent packs. The examples pack holds the shared art, the
hero rig, and the music. The game_test pack holds only demo sprites. `make
assets` builds both, and `make check-assets` and `make check-assets-repro`
cover both. The two packs do not share art.

Each `pack.json` names the palette, the atlas, every sheet, every rig, and the
audio source. `assetc` reads that list and writes the pack. `trackc` renders one
song for a quick check. `assetc build` renders every song into the examples
pack. The game_test pack has no audio, so it needs no SoundFont.

## Prerequisites

Run `make doctor` first. It reports each tool and never installs anything.

| Tool | Why it is needed |
|---|---|
| `make`, `bash`, Odin | Build and check the tree. `make odin` fetches the pinned Odin |
| `ffmpeg` | Encodes OGG. `make assets` and `make preview` need it |
| FluidR3_GM | Install `soundfont-fluid` (Arch) or `fluid-soundfont-gm` (Debian), download it on Windows, or set `SOUNDFONT` |

`make gate` works without the font and checks every song with the oscillator
fallback. `make assets` and `make check-assets-repro` stop when it is missing.

## Commands

| Command | What it does | Needs the font |
|---|---|---|
| `make doctor` | Reports the tools, the font, and the display | No |
| `make assets` | Builds a temp pack for each of the two sources, checks it, then replaces its pack | Yes |
| `make check-assets` | Checks both checked-in packs against their manifests | No |
| `make check-assets-repro` | Rebuilds both packs into temp dirs and diffs them | Yes |
| `make check-tracks` | Checks every song, stops on the first failure | No, it falls back |
| `make preview` | Writes sprite, rig, and audio images under `shots/assets` | No, it falls back |

## Layout

```text
assets/examples/source/
  pack.json                  palette, atlas, sheets, rigs, and audio
  palette.json               colors, copied to the pack root
  audio/audio.json           six SFX kinds and nine music entries
  audio/music/*.song.json    one tracker source per track
  sprites/*.vec.json         one sheet per scene or role
  sprites/hero.rig.json      bones, slots, and the wave animation

assets/examples/pack/
  manifest.json              every file with type and hash; images add dimensions, audio adds duration and peak
  sprites/atlas.png          one atlas for every sheet without output
  sprites/atlas.json         tile names, rects, and origins
  sprites/*.png              standalone images, such as the menu background
  sprites/hero.rig.json      compiled rig
  audio/sfx/*.wav            22050 Hz mono effects
  audio/music/*.ogg          44100 Hz stereo music
  README.md                  checked in and preserved by the build
  report.json                local build log, ignored by git
```

Both trees group by media type. Sound lives under `audio/` on each side, and
art under `sprites/` on each side. A file name carries the scene, so the music
is `audio/music/factory.ogg` and not `factory/music.ogg`.

## The loop

1. Read the format guide: `docs/guides/vector_assets.md` for art,
   `docs/guides/music.md` for songs, and `docs/recipes/skeleton.md` for rigs.
2. Edit the text source under `assets/examples/source/`. For a song, start with
   `bin/trackc check` before a full build.
3. Run `make assets`, then `make check-assets`.
4. Run `make preview`, then open the images in `shots/assets/`.
5. Fix the source from the diagnostic and repeat from step 3.
6. Before a commit, run `make check-assets-repro` and `make gate`.

## Read a report

```text
warning: /usr/share/soundfonts/FluidR3_GM.sf2: pdta: font uses modulators, which the parser ignores
error: sprites/ui.vec.json: parts[2].shapes[0].fill: unknown color or palette reference (expected: palette:name, #RRGGBB, or #RRGGBBAA) (actual: palette:gold2)
```

The parts are severity, file, field, and message. Expected and actual appear
when the tool can name them. An error goes to stderr. A warning goes to stdout
and does not fail the command. Exit codes are 0 for success, 1 for a failed
build, check, or preview, and 2 for a usage error.

`assets/examples/pack/report.json` holds the same diagnostics as JSON. Git ignores
it. `manifest.json` is the durable record.

`bin/trackc check` prints one audio block:

```text
song check: 44100 Hz, 4 channels, 470400 frames, 10.667 s
  peak 0.292376  rms 0.061084  dc -0.000996  clipped 0  silent false  notes 28
```

Preview images land here:

| File | What it shows |
|---|---|
| `shots/assets/sprites.png` | One cell per tile and image, with a pivot cross on atlas tiles |
| `shots/assets/preview.json` | Each cell name, its rect, source rect, and atlas pivot |
| `shots/assets/<rig>_poses.png`, `<rig>_<animation>_strip.png` | Five poses, then frames across each animation |
| `shots/assets/audio/<track>.wave.png`, `.spec.png` | Waveform and spectrogram for one pack track |
| `shots/assets/tracks/<song>.wave.png`, `.piano.png` | Stereo waveform, and one rectangle per note |

`shots/` is ignored by git. Do not commit the preview images.

## Schemas

The JSON schemas are in `docs/schemas/`:

- [`pack.schema.json`](../schemas/pack.schema.json) for `pack.json`.
- [`vec.schema.json`](../schemas/vec.schema.json) for `.vec.json`.
- [`rig.schema.json`](../schemas/rig.schema.json) for `.rig.json`.
- [`song.schema.json`](../schemas/song.schema.json) for `.song.json`.

A schema is a guide for your editor. The Odin parser is authoritative: it
decides what a build accepts. A schema that disagrees with the parser is a bug.

## Budgets

The check fails when a pack crosses a budget.

| Budget | Limit | Detail |
|---|---|---|
| Atlas side | `atlas.max_width` and `max_height`, at most 16384 | The examples use 1024 |
| Pack size | 16 MiB | Total bytes of every file in the pack |
| Web `#load` total | 4 MiB | Sum of the listed PNG, JSON, WAV, and OGG files |
| Music track | 20 s per OGG | Read from the OGG file |
| SFX | 1.0 s per WAV | Read from the WAV file |

Each music track is built to peak 0.6. The manifest expects a decoded peak from 0.5 to 0.8.

## Determinism

A second build on the same machine produces the same bytes when the same Odin
tool builds the pack, the same `ffmpeg` and libvorbis version encodes the OGG
files, and the source text is unchanged.

The OGG stream serial is fixed and every page CRC is corrected. Those steps do
not make the bytes identical across encoder versions. A WAV render does not use
`ffmpeg`, so its bytes are identical on every run. The song renderer is
deterministic, and the noise wave uses a fixed seed.

`make check-assets-repro` builds into a temp directory and diffs every file
except `README.md` and `report.json`. Run it on one machine, not across two.

## Common failures

| Symptom | Likely cause | Fix |
|---|---|---|
| `soundfont missing: install soundfont-fluid (Arch) or fluid-soundfont-gm (Debian), or set SOUNDFONT=<path>` | `make assets` ran without the font | Install the package, or set `SOUNDFONT`, then run `make assets` |
| `path must be relative and stay inside the pack root` | A path starts with `/`, `..`, or leaves the pack | Use a pack-relative path |
| `unknown field "foo"` | A key is misspelled or not in the schema | Remove the key or fix its spelling |
| `soundfont has no preset for song instrument "bass", bank 0 program 38` | The bank or program is wrong, or the font lacks it | Change the preset, or use drum bank 128 |
| `song clips` | The mix is too loud for the shared `volume` | Lower an instrument `volume` or a cell `VOL` |
| `song is silent` | No note plays, or every note is cut early | Check the notes, instrument ids, and `Cnn` effects |
| `pattern "a" row 3 channel 1: cell has too many fields` | A cell holds five or more fields | Use `NOTE INST VOL` or `NOTE INST VOL EFFECT` |
| `atlas entries do not fit in the maximum atlas size` | The sheets hold more art than the atlas can pack | Raise the maximum, shrink a part, or use a standalone sheet |

An atlas overflow can also report `atlas entry is larger than the usable atlas area`.

## Do not edit generated files

`assets/examples/pack/` is build output, with one exception: `README.md` is checked
in and preserved. Do not edit `manifest.json`, the atlas, the PNG files, the
audio files, the compiled rigs, or `report.json` by hand. Change the source
under `assets/examples/source/` and run `make assets`.

## See also

- [`docs/guides/vector_assets.md`](vector_assets.md) and
  [`docs/guides/music.md`](music.md): source formats and render rules.
- [`docs/recipes/`](../recipes/): vector asset, rig, and music recipes.
