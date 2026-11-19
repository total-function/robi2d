# Vector assets

The vector pipeline draws sprite images from JSON shape descriptions. It also
compiles rig sources into JSON skeletons for animated parts, renders tracker
music sources, and synthesizes the pack sound effects. The source is text, so a
diff shows what changed. The build writes a pack of PNG images, one atlas, a
manifest, compiled rigs, WAV and OGG audio, and a report.

The pipeline is reproducible on one machine with the same Odin tool and the
same `ffmpeg`/libvorbis version. The fixed OGG serial and CRCs do not make the
bytes identical across encoder versions. The manifest records a sha256 for
every file, so a change is visible.

The build, check, preview, and repair loop is in
`docs/guides/asset_workflow.md`. The JSON schemas for editors are in
`docs/schemas/`.

## Commands

| Command | What it does |
|---|---|
| `make build-assetc` | Builds the `bin/assetc` tool |
| `make build-trackc` | Builds the `bin/trackc` tool |
| `make assets` | Builds `bin/assetc`, builds both sources into temp packs, checks them, then replaces both packs |
| `make check-assets` | Builds `assetc`, then checks both packs |
| `make check-assets-repro` | Rebuilds both packs into temp dirs and diffs every file except `README.md` and `report.json` |
| `make check-tracks` | Builds `trackc`, then checks every song source in sorted order |
| `make preview` | Builds `assetc` and `trackc`, then writes previews for both packs under `shots/assets` |

The `make` targets build the tool. To use the CLI directly, run
`make build-assetc` and `make build-trackc` first:

```sh
make build-assetc
# Use the path your system package installs.
SOUNDFONT=/usr/share/soundfonts/FluidR3_GM.sf2
bin/assetc build --source assets/examples/source --out assets/examples/pack --root assets/examples/pack \
  --soundfont "$SOUNDFONT" --soundfont-license MIT
bin/assetc check --pack assets/examples/pack --soundfont "$SOUNDFONT"
bin/assetc preview --pack assets/examples/pack --out shots/assets
bin/assetc --help
bin/assetc build --help

make build-trackc
bin/trackc check --song assets/examples/source/audio/music/launcher.song.json \
  --soundfont "$SOUNDFONT"
bin/trackc build --song assets/examples/source/audio/music/launcher.song.json --out /tmp/launcher.wav \
  --soundfont "$SOUNDFONT"
bin/trackc preview --song assets/examples/source/audio/music/launcher.song.json --out shots/assets/tracks \
  --soundfont "$SOUNDFONT"
bin/trackc --help
```

The MIT-licensed FluidR3_GM font is a system package: `soundfont-fluid` on Arch
or `fluid-soundfont-gm` on Debian. `make assets` and
`make check-assets-repro` need it. `make gate` does not: without the font,
`check-tracks` uses the oscillator fallback and `check-assets` checks the pack
without the font.

`assetc build` copies the source palette into the pack root. Pass
`--no-palette-copy` to leave it out. A pack built with `--no-palette-copy` is
not self-contained and has no manifest palette.

`assetc` and `trackc` exit 0 on success, 1 on a build, check, or preview
failure, and 2 on a usage error. A check warning is printed and does not fail
the command.

Run the tool from the repo root. Without `--root`, the manifest `root` field is
the output path relative to the working directory, or `.` when the output is
outside it. The Makefile passes `--root assets/examples/pack` so the field stays
stable.

## Source layout

The source pack is a directory with `pack.json`, a palette, one or more
`.vec.json` sheets, optional `.rig.json` rigs, and an optional audio source. The
audio source is `audio/audio.json` plus one `.song.json` per music track. The
real pack is:

```text
assets/examples/source/
  pack.json                     # palette, atlas, sheets, rigs, and audio
  palette.json                  # colors, copied to the pack root
  audio/
    audio.json                  # six SFX kinds and nine music entries
    music/
      launcher.song.json        # one tracker source per music track
      factory.song.json
      ...
  sprites/
    ui.vec.json                 # eight icons and the badge
    menu_background.vec.json    # one 1280x720 image
    hero.vec.json               # six smooth hero parts
    hero.rig.json               # hero bones, slots, and the wave animation
    bullet_heaven.vec.json      # player, enemy, shot, gem, and particle
    trials.vec.json             # 32x32 tire
    bunny.vec.json              # standalone bunny output image
```

`sprites/ui.vec.json` has no `output`, so its parts share the atlas. That file
holds only the eight 16x16 UI icons and the 48x48 badge. The shared atlas image
also holds the six smooth hero parts from `sprites/hero.vec.json`, the five bullet
heaven sprites from `sprites/bullet_heaven.vec.json`, and the 32x32 trials tire
from `sprites/trials.vec.json`.
`sprites/menu_background.vec.json` has one part and writes
`sprites/menu_background.png`. `sprites/bunny.vec.json` writes
`sprites/bunny.png`. Both sheets use `pixel` mode at scale 1.
`sprites/hero.vec.json` uses smooth mode at scale 2. `assets/examples/pack/` is the
pack the examples load. The game_test demo keeps a second pack under
`assets/game_test/`, with its own `source/` and `pack/` folders and the same
folder shape. The two packs do not share art.

The menu background sheet is long because the checkerboard is one 32x32 rect per
slate cell. The rest is a deep base, the arena circles and rings, eight slate
spokes, four cyan spokes, four corner marks, and two borders.

`pack.json` lists the palette, the atlas settings, every sheet, every rig, and
the audio source:

```json
{
  "version": 1,
  "name": "examples",
  "palette": "palette.json",
  "atlas": {
    "image": "sprites/atlas.png",
    "descriptor": "sprites/atlas.json",
    "max_width": 1024,
    "max_height": 1024,
    "padding": 2
  },
  "sheets": [
    "sprites/ui.vec.json",
    "sprites/menu_background.vec.json",
    "sprites/hero.vec.json",
    "sprites/bullet_heaven.vec.json",
    "sprites/trials.vec.json",
    "sprites/bunny.vec.json"
  ],
  "rigs": [
    "sprites/hero.rig.json"
  ],
  "audio": "audio/audio.json"
}
```

The `rigs` and `audio` fields are optional. A missing field means the pack has
no rigs or no audio.

`palette.json` names the colors. A color reference is `palette:name`,
`#RRGGBB`, or `#RRGGBBAA`:

```json
{
  "colors": [
    {"name": "ink", "hex": "#10101C"},
    {"name": "gold", "hex": "#E8B84A"}
  ]
}
```

A sheet holds parts. A part without `output` goes to the pack atlas:

```json
{
  "version": 1,
  "name": "coin",
  "style": {"mode": "pixel", "scale": 2},
  "parts": [
    {
      "name": "coin",
      "size": [16, 16],
      "pivot": [8, 8],
      "shapes": [
        {"type": "circle", "cx": 8, "cy": 8, "r": 7, "fill": "palette:gold"},
        {"type": "circle", "cx": 8, "cy": 8, "r": 5, "fill": "palette:ink"}
      ]
    }
  ]
}
```

A sheet with `output` writes one standalone image. It must hold exactly one part:

```json
{
  "version": 1,
  "name": "logo",
  "output": "images/logo.png",
  "style": {"mode": "smooth", "scale": 4},
  "parts": [
    {
      "name": "logo",
      "size": [32, 16],
      "shapes": [
        {"type": "rect", "x": 0, "y": 0, "w": 32, "h": 16, "fill": "palette:ink"},
        {"type": "rect", "x": 4, "y": 4, "w": 24, "h": 8, "fill": "palette:gold"}
      ]
    }
  ]
}
```

Every path in the source is relative to the pack root. `atlas.image` and a sheet
`output` write under the build output directory.

## Rig sources

A `.rig.json` file binds art parts to bones and adds animations. The file is
strict JSON at version 1. Unknown fields, wrong types, and non-finite numbers are
errors. Every path is pack-relative.

```json
{
  "version": 1,
  "name": "hero",
  "art": "sprites/hero.vec.json",
  "output": "sprites/hero.rig.json",
  "bones": [
    {"name": "root"},
    {"name": "chest", "parent": "root", "offset": [0, -18], "length": 18},
    {"name": "arm", "parent": "chest", "offset": [12, -4], "length": 24}
  ],
  "slots": [
    {"part": "body", "bone": "chest", "z": 2},
    {"part": "arm", "bone": "arm", "z": 4}
  ],
  "animations": {
    "wave": {
      "duration": 1,
      "loop": true,
      "tracks": {
        "arm": {
          "rotate": [
            {"time": 0, "value": 0},
            {"time": 0.5, "value": -40},
            {"time": 1, "value": 0}
          ]
        }
      },
      "events": [
        {"time": 0.5, "name": "swish"}
      ]
    }
  }
}
```

Rules:

- `version`, `name`, `art`, `output`, and `bones` are required. `slots` and
  `animations` may be omitted or empty.
- `art` names a sheet in the same pack. That sheet must be an atlas sheet, so it
  has no `output` and its parts get atlas tiles.
- `output` is pack-relative and ends in `.json`. It must not collide with
  `pack.json`, the palette, the atlas image or descriptor, a sheet source, a
  sheet output, another rig source, or another rig output. A rig may use the
  same pack-relative path for its own source and output, because the source and
  the built pack are separate trees.
- Bone defaults are `[0, 0]` offset, `0` rotation, `[1, 1]` scale, and `0`
  length. A missing parent makes a root. Multiple roots are valid.
- Slot defaults are `[0, 0]` offset, `0` rotation, `[1, 1]` scale, and `0` z.
  `z` is an integer. Each part binds to one bone and appears in one slot.
- Bone, part, animation, and track names are unique. A parent must exist and a
  parent chain cannot cycle.
- A key `time` is in `[0, duration]`. Duplicate key times are errors. A track
  needs at least one key in one channel.
- Events are sorted by time, then name. Duplicate `(time, name)` pairs are
  errors. Event names are non-empty.

The table below lists the relation between source and compiled data.

| Source | Compiled |
|---|---|
| bone `parent` name | bone `parent` index, or `-1` for a root |
| slot `bone` name | slot `bone` index |
| slot `part` name | slot `tile` source rect and origin |
| `animations` map | `animations` array sorted by name |
| `tracks` map | `tracks` array sorted by bone index |
| key list | key array sorted by time |

## Compiled rigs

`assetc build` writes each rig at its `output` path. The file is deterministic,
pretty-printed, and ends in one newline. The manifest lists it with
`"type": "json"`.

```json
{
  "version": 1,
  "name": "hero",
  "atlas": "sprites/atlas.png",
  "bones": [
    {"name": "root", "parent": -1, "offset": [0.0, 0.0], "rotation": 0.0,
     "scale": [1.0, 1.0], "length": 0.0}
  ],
  "slots": [
    {"part": "body", "bone": 1, "offset": [0.0, 0.0], "rotation": 0.0,
     "scale": [1.0, 1.0], "z": 0,
     "tile": {"source": [2, 2, 36, 48], "origin": [18.0, 24.0]}}
  ],
  "animations": [
    {"name": "wave", "duration": 1.0, "loop": true,
     "tracks": [
       {"bone": 2,
        "rotate": [{"time": 0.0, "value": 0.0}]}
     ],
     "events": [{"time": 0.5, "name": "swish"}]}
  ]
}
```

`tile.source` is the atlas pixel rect `[x, y, w, h]`. `tile.origin` is the part
pivot multiplied by the sheet scale. `z` is an integer draw order. Slots are
stored in draw order: sorted by `z`, then by source order. A track removes a
channel when it has no keys.

`atlas` names the pack atlas image. A preview uses it, and a human reader can
see where the tiles live. The runtime does not load it.

To load and animate a compiled rig in a game, see `docs/recipes/skeleton.md`.

`assetc check` parses every JSON asset that has `bones` and `slots` with the
compiled rig parser. It reports bad indices, bad tiles, unsorted keys, key times
outside the duration, and unknown fields. Packs without rigs still pass.

## Audio sources

The audio source is `audio/audio.json`. It names six sound effects and nine
music entries. A music entry holds an output path and a tracker source:

```json
{"path": "audio/music/launcher.ogg", "song": "audio/music/launcher.song.json"}
```

The tracker sources live in `audio/music/`. `bin/trackc` renders each one at
44100 Hz stereo. `assetc build` renders the same source, normalizes to peak 0.6,
and writes the OGG. The sound effects come from the Odin SFX synth in
`tools/assetlib/audio.odin` and stay 22050 Hz mono WAV.

Every song instrument plays a sampled preset from an SF2 font. `assetc build`
loads one font from `--soundfont`, checks that every preset exists, and records
the font in the manifest:

```json
"soundfont": {
  "license": "MIT",
  "name": "FluidR3_GM.sf2",
  "sha256": "74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0"
}
```

The approved font is FluidR3_GM, MIT licensed. Install it with the
`soundfont-fluid` or `fluid-soundfont-gm` package. The Makefile searches the
usual system paths and also takes `SOUNDFONT=<path>`. `bin/assetc check
--soundfont <path>` checks the file against the manifest hash. A song also keeps
an oscillator fallback, so `--fallback-osc` builds the pack without a font.
`--soundfont-license` needs `--soundfont`, and `--soundfont` cannot be combined
with `--fallback-osc`.

The `.song.json` format, the SF2 fields, the render rules, the `trackc`
commands, and the repair loop are in `docs/guides/music.md`.

`ffmpeg` is the only external asset binary in the build. It encodes OGG music
and decodes OGG peaks in `make check-assets`. A missing `ffmpeg` adds a warning
and skips only the peak check. The font comes from a system package.

## Pose previews

`assetc preview` writes `<rig name>_poses.png` and one
`<rig name>_<animation>_strip.png` per animation for each compiled rig. The pose
sheet holds five poses across the first animation. A strip holds twelve frames
across the full animation duration. The rig is centered on a dark background,
and the atlas image comes from the compiled rig `atlas` field. Sampling is
nearest-neighbor. The images are deterministic. A missing atlas, a bad rig, or
an unsafe animation name becomes a report error.

`assetc preview` also writes `sprites.png`, `preview.json`, and one waveform and
one spectrogram per music track under `audio/`. `preview.json` records each
cell rect, source path, source rect, and the atlas pivot for a tile. A
standalone image has no pivot field. A pack without rigs writes only
`sprites.png`, `preview.json`, and the audio views.

`make preview` also runs `trackc preview` for every song source. It writes
`shots/assets/tracks/<name>.wave.png` and `<name>.piano.png`. The waveform shows
the stereo level, and the piano roll shows each note against time and pitch. The
target removes the old track views first, so a deleted song leaves no stale
image.

## Shapes

A shape has a `type` and a fill, a stroke, or both.

| Type | Fields |
|---|---|
| `path` | `d`: SVG path data |
| `rect` | `x`, `y`, `w`, `h` |
| `circle` | `cx`, `cy`, `r` |
| `ellipse` | `cx`, `cy`, `rx`, `ry` |
| `polygon` | `points`: at least three `[x, y]` pairs |
| `group` | `shapes`: child shapes, drawn in order |

A shape also takes `opacity` (0 to 255), `winding` (`nonzero` or `evenodd`), and
`transform`.

## Fills and strokes

A fill is a color string or a gradient object. A linear gradient has `color`,
`color2`, `from`, and `to`. A radial gradient has `color`, `color2`, `from`, and
`radius`.

```json
{"type": "rect", "x": 0, "y": 0, "w": 16, "h": 16,
 "fill": {"type": "linear", "color": "palette:ink", "color2": "palette:gold",
          "from": [0, 0], "to": [16, 16]}}
```

A stroke has `color`, `width`, `cap` (`butt`, `round`, or `square`), and `join`
(`miter`, `round`, or `bevel`). The default is width 1, a butt cap, and a miter
join.

```json
{"type": "circle", "cx": 8, "cy": 8, "r": 6,
 "stroke": {"color": "palette:ink", "width": 2, "cap": "round", "join": "round"}}
```

## Transforms

A transform is `translate` (`[x, y]`), `rotate` (degrees), and `scale`
(`[x, y]`). It applies scale first, then rotate, then translate. A parent group
transform applies after the child transform.

```json
{"type": "rect", "x": 0, "y": 0, "w": 8, "h": 8, "fill": "palette:gold",
 "transform": {"translate": [8, 0], "rotate": 45, "scale": [2, 2]}}
```

## Pixel and smooth mode

`style.mode` selects how a part is rasterized:

- `smooth` keeps the anti-aliased colors and alpha. This is the default.
- `pixel` snaps every visible pixel to a palette color. It needs a palette.

`style.scale` is an integer from 1 to 4. It multiplies the part size before the
rasterizer runs. A scaled part must stay within 4096 pixels on each side.

`pivot` is the anchor the atlas descriptor records. It is in shape units, and the
descriptor stores `pivot * scale` as the tile origin. The pivot does not move a
pixel in the rendered image. A centered pivot is `[w / 2, h / 2]` for a part with
size `[w, h]`.

## Pixel art notes

The pixel rasterizer uses one vertical sample and snaps each pixel to the
palette. That makes hard-edged art possible, but two effects are worth knowing.

**Edges over transparency fade out.** A partial edge pixel below alpha 128
becomes transparent. Draw a one-pixel diagonal line with a path stroke through
pixel centers, for example `M3.5 3.5 L12.5 12.5`. A stroke at integer
coordinates can lose an endpoint or gain a neighbor. The `close` and `bug`
icons use pixel-center path strokes and match the legacy sprites.

**Edges over an opaque shape blend and snap.** A partial edge pixel keeps alpha
255, so the blend of two palette colors can snap to a third. This adds a
one-pixel halo around thin lines. Avoid it with geometry that covers whole
pixels:

- Draw one-pixel borders and cardinal lines as filled `rect` shapes. A `rect`
  stroke of width 1 straddles the path, so the right and bottom sides can grow
  by one pixel. The badge and menu border use four one-pixel bars instead.
- Draw a diagonal line over an opaque background as a four-point `polygon`.
  The polygon is one pixel wide in x and its half-pixel edges make each row
  cover one full pixel. The menu background uses this for its spokes. The
  cyan spokes are exact 45-degree lines, so their tips can differ from the
  legacy art by one pixel.
- Draw a small hole or overlay that lands on more than one color as one-row
  rects. The gear hole and one bug leg pixel are rects, because an anti-aliased
  circle or path would blend into the stone or purple underneath.

A stroked circle of radius `r` and width `w` covers `r - w / 2` to `r + w / 2`.
A legacy ring at radius `R` with thickness `t` therefore becomes a circle at
`R - t / 2` with stroke width `t`. For example, the logo ring at 6.5 with
thickness 1.5 is a circle at 5.75 with stroke 1.5.

Keep overlapping shapes in legacy draw order. A later shape must paint over an
earlier one, not the other way around.

Circle boundaries can differ from the legacy per-pixel circle by a few pixels.
The vector circle uses coverage and the legacy circle tests pixel centers, so
the two disagree at some boundary pixels. The difference is small and does not
change the shape.

## What to edit

Edit these by hand:

- `assets/examples/source/pack.json`, `palette.json`, `audio/audio.json`, every
  `.song.json` song, every `.vec.json` sheet, and every `.rig.json` rig.
- `tools/assetc/main.odin` when the command itself must change.
- `tools/trackc/main.odin` when the song command itself must change.
- `docs/guides/music.md` when the song format or the render rules change.
- This guide and the commands that point at it.
- `assets/examples/pack/README.md`: this file is checked in and preserved by the
  build. Edit this file and the next build keeps it. If it is deleted, restore
  it from git. Do not add a source copy.

Do not edit these by hand:

- `assets/examples/pack/`, except `README.md`: generated output. Run `make assets`
  instead.
- `manifest.json`, `palette.json` in the pack, the atlas, the PNGs, the audio
  files, and the compiled rigs: all are build output.

`assets/examples/pack/report.json` is a local build log. The build writes it, the
check ignores it, and `.gitignore` keeps it out of the repository. The manifest
holds the sha256 for every checked-in file, so the report adds nothing to a
commit.

After a source change, run `make assets`. Use `make preview` to look at the
result before a commit.

## Budgets

`assetc check` fails when a pack crosses a budget.

| Budget | Limit |
|---|---|
| Atlas side | `atlas.max_width` and `max_height`, at most 16384 |
| Pack size | 16 MiB total |
| Web `#load` total | 4 MiB of listed PNG, JSON, WAV, and OGG files |
| Music track | 20 s per OGG |
| SFX | 1.0 s per WAV |

The current pack uses about 2.0 MB, with a 1.9 MB web load total. The longest
music track is 16 s and the longest effect is 0.4 s.

## Current limits

- No text, filters, masks, or clip paths.
- A radial gradient needs a uniform composed transform. A non-uniform scale or a
  shear is an error.
- A group cannot set a fill, a stroke, opacity, or winding. Set those on its
  children.
- An output sheet must hold exactly one part, so one image per output file.
- One atlas per pack. All sheets without `output` share it.
- One style per sheet. A part cannot set its own mode or scale.
- The palette holds at most 32 colors, and every color must be unique.
- One rig can bind a part to one bone. There are no skins, attachment swapping,
  or mesh deformation. A scene can aim a two-bone chain with
  `skeleton_ik_two_bone`; see `docs/recipes/skeleton.md`.
- A rig part must come from one atlas sheet. A sheet with `output` has no atlas
  tiles.
- An `sf2` song instrument reads a font preset. Modulators and filters are
  ignored, a stereo-linked sample plays as mono, and the velocity is fixed. See
  `docs/guides/music.md`.
- A song channel is monophonic. There is no real-time tracker playback and no
  GUI tracker.

## The generated pack

`assets/examples/pack/` is the built pack from `assets/examples/source`. Every
example loads it. The skeleton demo uses `sprites/atlas.png` and
`sprites/hero.rig.json` from the same pack. The game_test demo loads its own
pack, `assets/game_test/pack/`, built from `assets/game_test/source`. `make
assets` builds both packs, and `make check-assets` checks both. `make gate` runs
`make check-assets` and `make check-tracks`, so a missing or altered file in
either pack fails the gate, and so does a song that clips, goes silent, or holds
a bad row.

The build is reproducible on one machine with the same Odin tool and the same
`ffmpeg`/libvorbis version. A second `make assets` then leaves the pack bytes
unchanged, including every compiled rig and every OGG. A song source renders the
same samples on every run. The OGG bytes depend on the encoder version even with
the fixed serial and CRCs.
`assets/examples/pack/manifest.json` records a sha256 for every committed file, and
`bin/assetc check --pack assets/examples/pack` verifies them.

The checked-in source is the JSON. A temporary helper outside the repository
produced the repeated rows. Do not add a generator script for it. Edit the
`.vec.json` files and rebuild instead.
