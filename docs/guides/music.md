# Music tracks

Music is written as a text tracker source, a `.song.json` file. `bin/trackc`
renders the source at 44100 Hz stereo and writes WAV or OGG. The asset build
uses the same renderer and the same normalize step, so a pack track and a
default `trackc build` of one source follow the same path to the encoder.

An instrument plays a sampled preset from a SoundFont (an SF2 file) or a
built-in oscillator. The oscillator is also the fallback when no font is
loaded.

The renderer is Odin, so no Python is involved. `ffmpeg` is the only external
binary in the render path, and it only encodes OGG. `curl` and `tar` fetch the
font once, and the fetch script is the only code that downloads anything.

The schema is `docs/schemas/song.schema.json`. The full build, check, preview,
and repair loop is in `docs/guides/asset_workflow.md`.

## Where the files live

```text
assets/src/examples/audio/
  audio.json                 # six SFX kinds and nine music entries
  songs/
    launcher.song.json       # one tracker source per track
    factory.song.json
    ...
assets/examples/
  shared/music/launcher.ogg  # built from the song source
  factory/music.ogg
  ...
```

`audio.json` names each output path and its song source:

```json
{"path": "shared/music/launcher.ogg", "song": "audio/songs/launcher.song.json"}
```

The `song` path is pack-relative and ends in `.song.json`. The effect
`sample_rate` in `audio.json` stays 22050. Music always renders at 44100 Hz with
two channels.

## Source format

The file is strict JSON at version 1. Unknown fields, duplicate keys, wrong
types, and non-finite numbers are errors.

| Field | Type | Rules |
|---|---|---|
| `version` | integer | must be 1 |
| `name` | string | optional, non-empty when present |
| `bpm` | integer | 1 to 1000 |
| `rows_per_beat` | integer | 1 to 16 |
| `channels` | array | 1 to 16 objects |
| `instruments` | array | 1 to 64 objects |
| `orders` | array | 1 to 1024 pattern names |
| `patterns` | object | 1 to 128 name to row-array entries |

A short song looks like this:

```json
{
  "version": 1,
  "name": "launcher",
  "bpm": 90,
  "rows_per_beat": 2,
  "instruments": [
    {"id": "pad", "kind": "osc", "wave": "triangle",
     "attack": 0.35, "decay": 0.4, "sustain": 0.6, "release": 0.9,
     "volume": 0.14, "pan": -0.4},
    {"id": "bass", "kind": "osc", "wave": "sine",
     "attack": 0.01, "decay": 0.18, "sustain": 0.55, "release": 0.25,
     "volume": 0.22, "pan": 0.0}
  ],
  "channels": [
    {"name": "pad", "instrument": "pad"},
    {"name": "bass", "instrument": "bass"}
  ],
  "orders": ["am", "f"],
  "patterns": {
    "am": [
      ["A-3 .. ..", "A-2 .. .."],
      ["...", "..."],
      ["C-5 .. ..", "E-2 .. .."],
      ["...", "..."]
    ],
    "f": [
      ["F-3 .. ..", "F-2 .. .."],
      ["...", "..."],
      ["A-4 .. ..", "C-3 .. .."],
      ["...", "..."]
    ]
  }
}
```

### Channels

A channel object is `{"name": "lead", "instrument": "lead-saw"}`. The `name` is
a non-empty unique string. The `instrument` is the `id` of an instrument in the
same file. A channel is monophonic: one voice plays at a time.

### Instruments

An oscillator instrument:

```json
{"id": "lead-saw", "kind": "osc", "wave": "saw",
 "attack": 0.005, "decay": 0.08, "sustain": 0.6, "release": 0.12,
 "volume": 0.5, "pan": 0.0}
```

| Field | Rules |
|---|---|
| `id` | required, non-empty, unique |
| `kind` | `osc` or `sf2` |
| `wave` | `sine`, `square`, `triangle`, `saw`, `noise`. Default `sine` |
| `attack` | seconds, 0 to 10. Default 0.005 |
| `decay` | seconds, 0 to 10. Default 0.08 |
| `sustain` | 0 to 1. Default 0.7 |
| `release` | seconds, 0 to 10. Default 0.12 |
| `volume` | 0 to 1. Default 0.5 |
| `pan` | -1 (left) to 1 (right). Default 0 |
| `bank`, `program` | integers 0 to 128 and 0 to 127. Required for `sf2`, rejected for `osc` |

An `sf2` instrument also keeps the oscillator fields, because they are the
fallback when no font is loaded. See [SF2 instruments](#sf2-instruments).

### SF2 instruments

An `sf2` instrument plays a sampled preset from a SoundFont. Set `kind`,
`bank`, and `program`:

```json
{"id": "bass", "kind": "sf2", "bank": 0, "program": 38,
 "wave": "saw", "attack": 0.004, "decay": 0.09, "sustain": 0.45,
 "release": 0.08, "volume": 0.47, "pan": -0.1}
```

| Field | Rules |
|---|---|
| `kind` | `sf2` |
| `bank` | 0 to 128. Bank 128 is the General MIDI drum bank |
| `program` | 0 to 127. The General MIDI program number |
| `wave`, `attack`, `decay`, `sustain`, `release` | The oscillator fallback. Unused when a font is loaded |
| `volume`, `pan` | The mixer trim, shared by both paths |

The font must hold the preset. A missing preset is an error when a font is
loaded. The renderer reads the preset envelope, root key, tuning, loop points,
pan, and attenuation from the font.

`volume` is the only gain control that both paths share. A sampled preset is
much quieter than a raw oscillator, so a volume that suits the font can clip
the oscillator fallback. Tune each song so both paths pass `trackc check`.

#### Drums

A drum channel uses bank 128 and program 0. The cell note is the drum key, not
a pitch. The examples use these keys:

| Cell | MIDI | Drum |
|---|---|---|
| `C-2` | 36 | kick |
| `D-2` | 38 | snare |
| `D#2` | 39 | clap |
| `F#2` | 42 | closed hi-hat |
| `A#2` | 46 | open hi-hat |

A channel is monophonic, so one drum sounds per row. Spread the kick, snare, and
hat across rows instead of stacking them.

#### Fetch the font

The approved font is FluidR3_GM, MIT licensed. Fetch it into the ignored cache:

```sh
make soundfonts
```

That runs `tools/fetch_soundfonts.sh`, which reads `tools/soundfonts.lock`. The
script links a copy from a standard system path when one exists, for example
`/usr/share/soundfonts/`. Otherwise it downloads the Debian archive, checks the
archive and SF2 SHA-256 values, and extracts one file. The cache is
`.tools/soundfonts/<id>/<file>`, with `LICENSE` and `SOURCE` beside it.

The font is never committed. `.tools` is ignored by git. To use another font,
pass its path to `--soundfont` or set `ROBI2D_SOUNDFONT`.

#### Point a command at a font

`trackc` resolves the font in this order:

1. `--fallback-osc` uses no font and plays the oscillator fallback.
2. `--soundfont <path>` loads that file.
3. `ROBI2D_SOUNDFONT` names the file when neither flag is set.

Without a font, a song that uses `sf2` prints one warning and plays the
fallback. `--require-soundfont` fails instead. With a font, a missing preset is
an error.

Two flag pairs contradict each other. `--fallback-osc` cannot be combined with
`--require-soundfont`, because one asks for the fallback and the other rejects
it. `--soundfont` cannot be combined with `--fallback-osc`, because one loads a
font and the other skips it. `trackc` exits 2 with a usage message on either
pair.

`assetc build` takes `--soundfont <path>`, `--soundfont-license <text>`, and
`--fallback-osc`. `--soundfont-license` needs `--soundfont`, and `--soundfont`
cannot be combined with `--fallback-osc`. The build records the font name and
SHA-256 in `manifest.json`:

```json
"soundfont": {
  "license": "MIT",
  "name": "FluidR3_GM.sf2",
  "sha256": "74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"
}
```

`bin/assetc check --soundfont <path>` checks the file against that hash.

#### SF2 limits

- Modulators are read and ignored. A font that relies on them sounds simpler.
- There is no filter. Filter generators are ignored.
- A stereo-linked sample plays as mono. The right half is not read.
- Velocity is fixed at 100. There is no velocity column.
- A channel is monophonic, so one sampled note plays at a time per channel.
- One note starts at most 8 sampled voices. Extra zones are skipped.
- The font is fetched over the network unless a system copy exists.

### Orders and patterns

`orders` selects patterns in playback order. An order may repeat a pattern, and
every order name must exist. Patterns may hold different row counts, from 1 to
256. Every pattern must be reachable from `orders`. An unreachable pattern is an
error.

### Cells

A row holds exactly one cell per channel. A cell is a string with three fields,
or four when it holds an effect:

```text
"NOTE INST VOL"
"NOTE INST VOL EFFECT"
"..."
```

| Field | Values |
|---|---|
| `NOTE` | `[A-G][-#][0-8]`, for example `C-4`, `F#3`, `A-0`. `...` is empty, `OFF` releases the note |
| `INST` | `..` keeps the channel instrument, else `01` to `64` selects an instrument by 1-based position |
| `VOL` | `..` keeps the channel volume, else `00` to `64` |
| `EFFECT` | `...` or a letter and two decimal digits |

The MIDI note is `(octave + 1) * 12 + semitone`, so `C-4` is 60.

All numbers in a cell are decimal. `"..."` alone is a fully empty cell. A
malformed cell is an error with the pattern, row, and channel in the message.

Effects:

| Effect | What it does |
|---|---|
| `Vnn` | sets a volume factor, `00` to `64` |
| `Pnn` | shifts the instrument pan, `00` to `99`. `64` is center |
| `Cnn` | cuts the playing note after `nn` rows, `00` to `99` |
| `Dnn` | delays the note on this row by `nn` rows, `00` to `15` |

`Vnn` multiplies the instrument volume for later notes on the channel. `Pnn`
adds `(nn - 64) / 64` to the instrument pan for later notes and clamps the
result to -1 to 1.

## Rendering

The render is deterministic. It uses these rules:

- `seconds_per_row = 60 / (bpm * rows_per_beat)`.
- `delay_rows` is the largest `Dnn` on a note cell over the played rows.
- `frames = round((total_rows + delay_rows) * seconds_per_row * 44100)`, at
  least 1.
- Rows play in `orders` sequence, then in row order inside each pattern.
- A new note releases the current voice and starts a new one. The release tail
  keeps sounding. `OFF` and `Cnn` release the voice.
- A delayed note can fall past the musical end. The `delay_rows` tail keeps it
  audible, so a render can be longer than `song_duration`.
- Channel state starts at the channel instrument, volume 64, and pan 64. A cell
  `INST` or `VOL` changes the state. The change applies to that note and later
  rows.
- The envelope is a linear attack to 1, a hold at 1, a linear decay to
  `sustain`, then a linear release to 0. Release starts from the current level.
- An `sf2` voice takes its envelope, pitch, loop, pan, and attenuation from the
  font. The instrument `wave` and envelope fields apply only to the oscillator
  fallback.
- The waves are `sine`, `square`, `triangle`, `saw`, and `noise`. Noise uses a
  fixed seed, so it renders the same samples on every run.
- Gain is `instrument.volume * channel_volume / 64 * effect_volume / 64`.
  `channel_volume` comes from the cell `VOL`, and `effect_volume` comes from
  `Vnn`.
- Pan is equal power: `left = sqrt((1 - pan) / 2)` and
  `right = sqrt((1 + pan) / 2)`.
- Voices sum into one mono bus per channel for the level report, then mix into
  the stereo output.
- The output gets a 10 ms linear fade in and fade out. The render does not
  normalize and does not clamp the samples.

The output is 44100 Hz stereo. SFX stay 22050 Hz mono WAV. `assetc check`
caps one music OGG at 20 s and one effect WAV at 1.0 s.

## Commands

```sh
make soundfonts
make build-trackc
bin/trackc build --song assets/src/examples/audio/songs/launcher.song.json --out /tmp/launcher.wav \
  --soundfont .tools/soundfonts/fluid-r3-gm/FluidR3_GM.sf2
bin/trackc check --song assets/src/examples/audio/songs/launcher.song.json \
  --soundfont .tools/soundfonts/fluid-r3-gm/FluidR3_GM.sf2
bin/trackc check --song assets/src/examples/audio/songs/launcher.song.json --fallback-osc
bin/trackc preview --song assets/src/examples/audio/songs/launcher.song.json --out shots/assets/tracks \
  --soundfont .tools/soundfonts/fluid-r3-gm/FluidR3_GM.sf2
bin/trackc --help
bin/trackc build --help
```

| Command | Flags | Result |
|---|---|---|
| `trackc build` | `--song <file> --out <file> [--format wav\|ogg] [--report <file>] [--no-normalize] [--soundfont <path>] [--fallback-osc \| --require-soundfont]` | Renders and writes a file |
| `trackc check` | `--song <file> [--report <file>] [--soundfont <path>] [--fallback-osc \| --require-soundfont]` | Renders and checks the levels |
| `trackc preview` | `--song <file> --out <dir> [--name <stem>] [--soundfont <path>] [--fallback-osc \| --require-soundfont]` | Writes two PNG files |

The font flags are described in [SF2 instruments](#sf2-instruments). Without a
font, a song that uses `sf2` prints one warning and plays the oscillator
fallback. The report names the font and the first 12 hex digits of its SHA-256.

`build` takes the format from `--format` or the output suffix. An explicit format
must agree with the suffix. The build normalizes the samples to peak 0.6 unless
`--no-normalize` is set. A raw render that clips or is silent still writes the
file and prints a warning.

`check` fails on a parse error, a render error, clipping, silence, or a DC
offset. A warning is printed and does not fail the check.

`preview` writes `<dir>/<stem>.wave.png` and `<dir>/<stem>.piano.png`. The stem
defaults to the source base name with `.song.json` removed. The waveform is
640x128 and shows the stereo minimum and maximum per column. The piano roll is
640x128 and draws one rectangle per note, colored per channel. Both images span
the whole render, so a `Dnn` note sits at its delayed row. A note stops at its
`OFF` cell or at the delayed start of the next note on its channel.

Exit codes:

| Code | Meaning |
|---|---|
| 0 | success |
| 1 | build, check, or preview failure |
| 2 | usage error |

`trackc` needs no Python and no new external binary. `ffmpeg` encodes OGG.

## Report contents

`check` and `build` print one block:

```text
song check: 44100 Hz, 4 channels, 470400 frames, 10.667 s
  soundfont: FluidR3_GM.sf2 sha256 74594e8f4250
  peak 0.292376  rms 0.061084  dc -0.000996  clipped 0  silent false  notes 28
  pad-low: notes 4  peak 0.284796  rms 0.069520
  pad-high: notes 4  peak 0.110059  rms 0.020823
  bass: notes 8  peak 0.220310  rms 0.068160
  sparkle: notes 12  peak 0.240228  rms 0.027964
```

The `soundfont` line appears only when a font is loaded.

`--report <file>` writes the same numbers as pretty JSON with sorted keys:

| Field | Meaning |
|---|---|
| `sample_rate`, `channels`, `frames`, `duration` | render shape |
| `peak`, `rms` | highest sample and root mean square over the stereo output |
| `dc_offset` | mean sample value |
| `clipped_samples` | samples with `abs(sample) >= 0.999` |
| `silent` | true when peak < 0.001 or RMS < 0.0005 |
| `note_count` | note cells, not `OFF` cells |
| `per_channel` | name, notes, peak, and RMS for each channel bus |
| `soundfont`, `soundfont_sha256` | the font base name and full hash. Present only when a font is used |

The check fails with `.Clipping` when a sample clips, `.Silent` when the render
is silent, and `.Dc_Offset` when `abs(dc_offset) > 0.02`. Clipping wins over
silence, and silence wins over DC.

## Make targets

| Command | What it does |
|---|---|
| `make soundfonts` | Fetches the approved SoundFonts into `.tools/soundfonts` |
| `make build-trackc` | Builds `bin/trackc` |
| `make check-tracks` | Runs `trackc check` on every song source in sorted order, with the font when it exists |
| `make preview` | Writes sprite, rig, and audio previews, plus one waveform and one piano roll per song |
| `make assets` | Builds and checks the pack, including every song, and records the font hash |

`make soundfonts` runs `tools/fetch_soundfonts.sh`. It checks the standard system
paths first and downloads only when no copy exists. It is safe to run twice.

`make check-tracks` uses `--soundfont` when
`.tools/soundfonts/fluid-r3-gm/FluidR3_GM.sf2` exists and `--fallback-osc` when
it does not. So the gate passes without the font, but the sampled mix is only
checked when the font is present.

`make check-tracks` stops on the first bad song, so the trackc diagnostics name
the failing file and field. It prints one final line, for example
`check-tracks: 9 songs ok`.

`make preview` removes old track previews first, so a deleted song leaves no
stale image. It writes `shots/assets/tracks/<name>.wave.png` and
`shots/assets/tracks/<name>.piano.png`. `shots/` is ignored by git.

## Determinism

The same source renders identical samples on every run, and a written file holds
identical bytes on one machine with the same `ffmpeg`/libvorbis version. The
noise wave uses a fixed seed, the report JSON sorts its keys, and the pack build
normalizes each track.

The OGG stream serial is fixed and every page CRC is corrected, but the bytes
still depend on the encoder version. A different `ffmpeg` or libvorbis version
can change the OGG payload. A WAV file does not depend on `ffmpeg`, so its bytes
are identical on every run.

## Repair loop

1. Run `make soundfonts` once. The sampled mix is only checked with the font.
2. Run `make check-tracks`.
3. Read the diagnostic. It names the file and a field path, for example
   `patterns.am.3.1` or `channels.0.instrument`.
4. Fix the row or field in the `.song.json` source.
5. Run `make check-tracks` again.
6. Run `make assets` to rebuild the pack.
7. Run `make preview` and look at `shots/assets/tracks/`.

If the check fails on a level, read the report. A high peak with a nonzero
`clipped_samples` means the mix is too loud. Lower an instrument `volume` or a
cell `VOL`. A silent render means the notes or the channel instruments are
wrong.

If the diagnostic says the font has no preset, the bank or program is wrong.
The message names the instrument id, the bank, and the program. The drum bank is
128. Change the preset, or fetch a font that holds it.

If a sampled mix is fine but the oscillator fallback clips, the shared `volume`
is too high for both paths. Lower it until both `trackc check --soundfont` and
`trackc check --fallback-osc` pass.

## Current limits

- Modulators and filter generators are read and ignored.
- A stereo-linked sample plays as mono.
- Velocity is fixed at 100, and a channel is monophonic.
- Every effect field in a cell is two decimal digits, so the ranges are `V00`
  to `V64`, `P00` to `P99`, `C00` to `C99`, and `D00` to `D15`.
- The renderer has no duration cap. `trackc` renders a long song until the
  allocation fails. `assetc check` rejects a pack OGG longer than 20 s.
- There is no real-time tracker playback in the engine and no GUI tracker.
- OGG bytes depend on the encoder version.
