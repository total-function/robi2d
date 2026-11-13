# Music tracks

Music is written as a text tracker source, a `.song.json` file. `bin/trackc`
renders the source at 44100 Hz stereo and writes WAV or OGG. The asset build
uses the same renderer and the same normalize step, so a pack track and a
default `trackc build` of one source follow the same path to the encoder.

The renderer is Odin, so no Python is involved. `ffmpeg` is the only external
binary, and it only encodes OGG.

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
| `bank`, `program` | integers 0 or greater. Required for `sf2`, rejected for `osc` |

`kind: "sf2"` parses in M4 but does not play a sample yet. It renders with the
oscillator fallback and uses `triangle` unless `wave` is set. The parser adds one
warning per song: `sf2 instruments render with the oscillator fallback in M4`.
M5 adds real SF2 playback.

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
- The envelope is linear attack to 1, linear decay to `sustain`, hold, then
  linear release to 0. Release starts from the current level.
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

The output is 44100 Hz stereo. SFX stay 22050 Hz mono WAV.

## Commands

```sh
make build-trackc
bin/trackc build --song assets/src/examples/audio/songs/launcher.song.json --out /tmp/launcher.wav
bin/trackc check --song assets/src/examples/audio/songs/launcher.song.json
bin/trackc preview --song assets/src/examples/audio/songs/launcher.song.json --out shots/assets/tracks
bin/trackc --help
bin/trackc build --help
```

| Command | Flags | Result |
|---|---|---|
| `trackc build` | `--song <file> --out <file> [--format wav\|ogg] [--report <file>] [--no-normalize]` | Renders and writes a file |
| `trackc check` | `--song <file> [--report <file>]` | Renders and checks the levels |
| `trackc preview` | `--song <file> --out <dir> [--name <stem>]` | Writes two PNG files |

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
  peak 0.374793  rms 0.083836  dc 0.000000  clipped 0  silent false  notes 28
  pad-low: notes 4  peak 0.184992  rms 0.053056
  pad-high: notes 4  peak 0.154325  rms 0.042861
  bass: notes 8  peak 0.328120  rms 0.091624
  sparkle: notes 12  peak 0.139217  rms 0.033018
```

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

The check fails with `.Clipping` when a sample clips, `.Silent` when the render
is silent, and `.Dc_Offset` when `abs(dc_offset) > 0.02`. Clipping wins over
silence, and silence wins over DC.

## Make targets

| Command | What it does |
|---|---|
| `make build-trackc` | Builds `bin/trackc` |
| `make check-tracks` | Runs `trackc check` on every song source in sorted order |
| `make preview` | Writes sprite, rig, and audio previews, plus one waveform and one piano roll per song |
| `make assets` | Builds and checks the pack, including every song |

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

1. Run `make check-tracks`.
2. Read the diagnostic. It names the file and a field path, for example
   `patterns.am.3.1` or `channels.0.instrument`.
3. Fix the row or field in the `.song.json` source.
4. Run `make check-tracks` again.
5. Run `make assets` to rebuild the pack.
6. Run `make preview` and look at `shots/assets/tracks/`.

If the check fails on a level, read the report. A high peak with a nonzero
`clipped_samples` means the mix is too loud. Lower an instrument `volume` or a
cell `VOL`. A silent render means the notes or the channel instruments are
wrong.

## Current limits

- `sf2` instruments parse but render with the oscillator fallback. M5 adds real
  SF2 playback.
- Every effect field in a cell is two decimal digits, so the ranges are `V00`
  to `V64`, `P00` to `P99`, `C00` to `C99`, and `D00` to `D15`.
- There is no render duration cap. A very long song fails only when the
  allocation fails.
- A channel is monophonic. There is no per-channel polyphony.
- There is no real-time tracker playback in the engine and no GUI tracker.
- OGG bytes depend on the encoder version.
