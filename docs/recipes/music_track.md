# Music track recipe

Result: one music track in the pack, built from a text tracker source and
checked for clipping, silence, and a bad row.

A song is a tracker grid with channels, instruments, orders, and patterns.
`bin/trackc` renders one source at 44100 Hz stereo. `assetc build` renders it
again, normalizes it to peak 0.6, and writes the OGG into the pack.

## 1. Write the song source

Create `assets/examples/source/audio/music/coin.song.json`:

```json
{
  "version": 1,
  "name": "coin",
  "bpm": 90,
  "rows_per_beat": 2,
  "instruments": [
    {"id": "lead", "kind": "osc", "wave": "square",
     "attack": 0.005, "decay": 0.08, "sustain": 0.5, "release": 0.12,
     "volume": 0.22, "pan": 0.15},
    {"id": "bass", "kind": "sf2", "bank": 0, "program": 38,
     "wave": "sine", "attack": 0.01, "decay": 0.18, "sustain": 0.55,
     "release": 0.25, "volume": 0.42, "pan": 0.0}
  ],
  "channels": [
    {"name": "lead", "instrument": "lead"},
    {"name": "bass", "instrument": "bass"}
  ],
  "orders": ["a", "b"],
  "patterns": {
    "a": [
      ["C-4 .. ..", "C-2 .. .."],
      ["E-4 .. ..", "G-2 .. .."]
    ],
    "b": [
      ["F-4 .. ..", "F-2 .. .."],
      ["A-4 .. .. V48", "C-3 .. .."]
    ]
  }
}
```

`orders` selects patterns in playback order. A pattern may repeat. Every order
name must exist, and every pattern must be reachable from `orders`.

## 2. Read a cell

A row holds one cell per channel. A cell is a string with three fields, or four
when it carries an effect:

```text
"NOTE INST VOL"
"NOTE INST VOL EFFECT"
"..."
```

| Field | Values |
|---|---|
| `NOTE` | `[A-G][-#][0-8]`, for example `C-4`. `...` is empty, `OFF` releases |
| `INST` | `..` keeps the channel instrument, else `01` to `64` by instrument order |
| `VOL` | `..` keeps the channel volume, else `00` to `64` |
| `EFFECT` | `Vnn`, `Pnn`, `Cnn`, or `Dnn` |

The effects are `Vnn` for a volume factor, `Pnn` for a pan shift, `Cnn` for a
note cut after `nn` rows, and `Dnn` for a note delay. The example uses `V48`
to lower the lead for that row and later rows. A channel is monophonic, so a
drum channel sounds one drum per row.

## 3. Pick an instrument source

Two kinds exist:

- `"kind": "osc"` plays a built-in wave: `sine`, `square`, `triangle`, `saw`,
  or `noise`.
- `"kind": "sf2"` plays a sampled preset from the loaded SoundFont. `bank` is 0
  to 128 and `program` is 0 to 127. Bank 128 is the General MIDI drum bank. An
  `sf2` instrument also keeps `wave` and the envelope fields, because those are
  the oscillator fallback when no font is loaded.

`volume` and `pan` apply to both paths. The sampled path is often quieter, so a
volume that suits the font can still clip the fallback. Tune the song so both
paths pass the check. Install `soundfont-fluid` (Arch) or `fluid-soundfont-gm`
(Debian) for the approved font.

## 4. Add the music entry

Add one entry to `music` in `assets/examples/source/audio/audio.json`:

```json
{"path": "audio/music/coin.ogg", "song": "audio/music/coin.song.json"}
```

`path` is the output file in the pack. `song` is the pack-relative source. Both
paths must stay inside the pack root.

## 5. Check one song

```sh
make build-trackc
# Use the path your system package installs.
SOUNDFONT=/usr/share/soundfonts/FluidR3_GM.sf2
bin/trackc check --song assets/examples/source/audio/music/coin.song.json \
  --soundfont "$SOUNDFONT"
```

The check renders the song and prints the peak, RMS, DC offset, clipped sample
count, silent flag, note count, and per-channel levels. It fails on clipping,
silence, a DC offset, a parse error, or a render error.

To hear the mix, render a WAV:

```sh
bin/trackc build --song assets/examples/source/audio/music/coin.song.json \
  --out /tmp/coin.wav --soundfont "$SOUNDFONT"
```

`build` takes the format from `--format` or the output suffix. It normalizes to
peak 0.6 unless you pass `--no-normalize`.

## 6. Check every song

```sh
make check-tracks
```

The target checks every `*.song.json` in sorted order and stops on the first
bad song. It prints the failing report, then one final line such as
`check-tracks: 9 songs ok`. Without the font it checks the oscillator fallback.

## 7. Build and preview

```sh
make assets
make preview
```

`make assets` writes `assets/examples/pack/audio/music/coin.ogg` and records its
duration and peak in `manifest.json`. The pack check rejects an OGG longer than
20 s, so a 30 s source that passes `trackc check` still fails the pack build.

`make preview` writes two views for the pack track:
`shots/assets/audio/coin.wave.png` and `shots/assets/audio/coin.spec.png`.
It writes two views for the source under `shots/assets/tracks/`:
`coin.wave.png` shows the stereo level, and `coin.piano.png` shows one rectangle
per note, colored per channel.

Look for silent gaps, a flat clipped top, and notes that start on the wrong row.

## Repair loop

1. Run `make check-tracks`.
2. Read the diagnostic. It names the file and a field path, for example
   `patterns.a.3.1` or `instruments[1]`.
3. Fix that row or field in the `.song.json` source.
4. Run `make check-tracks` again, then `make assets` and `make preview`.

| Symptom | Diagnostic | Fix |
|---|---|---|
| Clipping | `song clips`, `clipped_samples` above 0 | Lower an instrument `volume` or a cell `VOL` |
| Silence | `song is silent`, `silent true` | Add notes, check channel instrument ids, and check `VOL 00` or `Cnn` |
| Missing preset | `soundfont has no preset for song instrument "bass", bank 0 program 38` | Change the preset, or use bank 128 for drums |
| No font | `trackc: the song needs a soundfont; pass --soundfont or set ROBI2D_SOUNDFONT`, or a warning that the oscillator fallback is used | Pass `--soundfont`, set `ROBI2D_SOUNDFONT`, or pass `--fallback-osc` |
| No font in a build | `needs a soundfont for instrument "bass" bank 0 program 38; pass --soundfont or --fallback-osc` | Pass `--soundfont`, or build with `--fallback-osc` |
| DC offset | `song has a DC offset` | Change the preset |
| Bad cell | `pattern "a" row 3 channel 1: cell has too many fields` | Use three or four fields, and check the note spelling |
| Fallback clips | A high peak with `--fallback-osc` | Lower `volume` until both paths pass |

If the fallback clips but the sampled mix is fine, lower the shared `volume`
and check both paths:

```sh
bin/trackc check --song assets/examples/source/audio/music/coin.song.json --fallback-osc
```

## See also

- [`docs/guides/music.md`](../guides/music.md): the full song format, render
  rules, effects, and SF2 limits.
- [`docs/guides/asset_workflow.md`](../guides/asset_workflow.md): the full
  build, check, preview, and repair loop.
- [`docs/schemas/song.schema.json`](../schemas/song.schema.json): the song
  schema.
