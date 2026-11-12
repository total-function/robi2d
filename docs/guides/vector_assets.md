# Vector assets

The vector pipeline draws sprite images from JSON shape descriptions. It also
compiles rig sources into JSON skeletons for animated parts and synthesizes the
pack audio. The source is text, so a diff shows what changed. The build writes a
pack of PNG images, one atlas, a manifest, compiled rigs, WAV and OGG audio, and
a report.

The pipeline is reproducible on one machine with the same Odin tool and the
same `ffmpeg`/libvorbis version. The fixed OGG serial and CRCs do not make the
bytes identical across encoder versions. The manifest records a sha256 for
every file, so a change is visible.

## Commands

| Command | What it does |
|---|---|
| `make build-assetc` | Builds the `bin/assetc` tool |
| `make assets` | Builds `bin/assetc`, builds `assets/src/examples` into a temp pack, checks it, then replaces `assets/examples` |
| `make check-assets` | Builds `assetc`, then checks `assets/examples` |
| `make check-assets-repro` | Builds into a temp dir with `--root assets/examples` and diffs every file except `README.md` and `report.json` |
| `make preview` | Builds `assetc`, then writes sprite, rig pose, and audio previews under `shots/assets` |

The `make` targets build the tool. To use the CLI directly, run
`make build-assetc` first:

```sh
make build-assetc
bin/assetc build --source assets/src/examples --out assets/examples --root assets/examples
bin/assetc check --pack assets/examples
bin/assetc preview --pack assets/examples --out shots/assets
bin/assetc --help
bin/assetc build --help
```

`assetc build` copies the source palette into the pack root. Pass
`--no-palette-copy` to leave it out. A pack built with `--no-palette-copy` is
not self-contained and has no manifest palette.

`assetc` exits 0 on success, 1 on a build, check, or preview failure, and 2 on a
usage error. A check warning is printed and does not fail the command.

Run the tool from the repo root. Without `--root`, the manifest `root` field is
the output path relative to the working directory, or `.` when the output is
outside it. The Makefile passes `--root assets/examples` so the field stays
stable.

## Source layout

The source pack is a directory with `pack.json`, a palette, one or more
`.vec.json` sheets, optional `.rig.json` rigs, and an optional audio source. The
real pack is:

```text
assets/src/examples/
  pack.json                     # palette, atlas, sheets, rigs, and audio
  palette.json                  # colors, copied to the pack root
  audio/
    audio.json                  # six SFX kinds and nine music tracks
  shared/
    atlas.vec.json              # eight icons and the badge
    menu_background.vec.json    # one 1280x720 image
  bullet_heaven/
    atlas.vec.json              # player, enemy, shot, gem, and particle
  trials/
    atlas.vec.json              # 32x32 tire
  bunnymark/
    bunny.vec.json              # standalone bunny output image
  demo/
    hero.vec.json               # six smooth hero parts
    hero.rig.json               # hero bones, slots, and the wave animation
```

`shared/atlas.vec.json` has no `output`, so its parts share the atlas. That file
holds only the eight 16x16 UI icons and the 48x48 badge. The shared atlas image
also holds the six smooth hero parts from `demo/hero.vec.json`, the five bullet
heaven sprites from `bullet_heaven/atlas.vec.json`, and the 32x32 trials tire
from `trials/atlas.vec.json`.
`shared/menu_background.vec.json` has one part and writes
`shared/menu_background.png`. `bunnymark/bunny.vec.json` writes
`bunnymark/bunny.png`. Both sheets use `pixel` mode at scale 1.
`demo/hero.vec.json` uses smooth mode at scale 2. `assets/examples/` is the one
pack the examples load.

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
    "image": "shared/atlas.png",
    "descriptor": "shared/atlas.json",
    "max_width": 1024,
    "max_height": 1024,
    "padding": 2
  },
  "sheets": [
    "shared/atlas.vec.json",
    "shared/menu_background.vec.json",
    "demo/hero.vec.json",
    "bullet_heaven/atlas.vec.json",
    "trials/atlas.vec.json",
    "bunnymark/bunny.vec.json"
  ],
  "rigs": [
    "demo/hero.rig.json"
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
  "art": "demo/hero.vec.json",
  "output": "demo/hero.rig.json",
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
  "atlas": "shared/atlas.png",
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

The temporary audio source is `audio/audio.json`. It names six sound effects and
nine music loops. The Odin synth in `tools/assetlib/audio.odin` builds the
samples, writes WAV effects, and writes OGG music through `ffmpeg`. M4 replaces
the synth tables with `.song.json` tracks.

`ffmpeg` is the only external asset binary. It encodes OGG music and decodes OGG
peaks in `make check-assets`. A missing `ffmpeg` adds a warning and skips only
the peak check.

## Pose previews

`assetc preview` writes `<rig name>_poses.png` for each compiled rig. The sheet
holds five poses across the first animation. The rig is centered on a dark
background, and the atlas image comes from the compiled rig `atlas` field.
Sampling is nearest-neighbor. The sheet is deterministic. A missing atlas or a
bad rig becomes a report error.

`assetc preview` also writes `sprites.png`, `preview.json`, and one waveform and
one spectrogram per music track under `audio/`. A pack without rigs writes only
`sprites.png`, `preview.json`, and the audio views.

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

- `assets/src/examples/pack.json`, `palette.json`, `audio/audio.json`, every
  `.vec.json` sheet, and every `.rig.json` rig.
- `tools/assetc/main.odin` when the command itself must change.
- This guide and the commands that point at it.
- `assets/examples/README.md`: this file is checked in and preserved by the
  build. Edit this file and the next build keeps it. If it is deleted, restore
  it from git. Do not add a source copy.

Do not edit these by hand:

- `assets/examples/`, except `README.md`: generated output. Run `make assets`
  instead.
- `manifest.json`, `palette.json` in the pack, the atlas, the PNGs, the audio
  files, and the compiled rigs: all are build output.

`assets/examples/report.json` is a local build log. The build writes it, the
check ignores it, and `.gitignore` keeps it out of the repository. The manifest
holds the sha256 for every checked-in file, so the report adds nothing to a
commit.

After a source change, run `make assets`. Use `make preview` to look at the
result before a commit.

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
- One rig can bind a part to one bone. There are no skins, IK, attachment
  swapping, or mesh deformation.
- A rig part must come from one atlas sheet. A sheet with `output` has no atlas
  tiles.

## The generated pack

`assets/examples/` is the built pack from `assets/src/examples`. Every example
loads it. The skeleton demo uses `shared/atlas.png` and
`demo/hero.rig.json` from the same pack. `make gate` runs `make check-assets`,
so a missing or altered pack file fails the gate.

The build is reproducible on one machine with the same Odin tool and the same
`ffmpeg`/libvorbis version. A second `make assets` then leaves the pack bytes
unchanged, including every compiled rig and every OGG. The OGG bytes depend on
the encoder version even with the fixed serial and CRCs.
`assets/examples/manifest.json` records a sha256 for every committed file, and
`bin/assetc check --pack assets/examples` verifies them.

The checked-in source is the JSON. A temporary helper outside the repository
produced the repeated rows. Do not add a generator script for it. Edit the
`.vec.json` files and rebuild instead.
