# Vector assets

The vector pipeline draws sprite images from JSON shape descriptions. The source
is text, so a diff shows what changed. The build writes a pack of PNG images, one
atlas, a manifest, and a report.

The pipeline is deterministic. The same source and the same tool give the same
pack bytes. The manifest records a sha256 for every file, so a change is visible.

## Commands

| Command | What it does |
|---|---|
| `make build-assetc` | Builds the `bin/assetc` tool |
| `make vector-assets` | Builds `bin/assetc`, then builds `assets/src/examples` into `assets/vector` and checks the pack |
| `make check-vector` | Builds `assetc`, then checks `assets/vector` |
| `make preview-vector` | Builds `assetc`, then writes a contact sheet under `shots/assets/vector` |

The `make` targets build the tool. To use the CLI directly, run
`make build-assetc` first:

```sh
make build-assetc
bin/assetc build --source assets/src/examples --out assets/vector
bin/assetc check --pack assets/vector
bin/assetc preview --pack assets/vector --out shots/assets/vector
bin/assetc --help
bin/assetc build --help
```

`assetc build` copies the source palette into the pack. Pass
`--no-palette-copy` to leave it out. A pack built with `--no-palette-copy` is
not self-contained and has no manifest palette.

`assetc` exits 0 on success, 1 on a build, check, or preview failure, and 2 on a
usage error. A check warning is printed and does not fail the command.

Run the tool from the repo root. The manifest `root` field is relative to the
working directory, so another directory changes that field.

## Source layout

The source pack is a directory with `pack.json`, a palette, and one or more
`.vec.json` sheets. The real pack is:

```text
assets/src/examples/
  pack.json
  palette.json                  # copy of assets/examples/shared/palette.json
  shared/
    atlas.vec.json              # eight 16x16 icons and one 48x48 badge
    menu_background.vec.json    # one 1280x720 image
```

`shared/atlas.vec.json` has no `output`, so its nine parts share the atlas.
`shared/menu_background.vec.json` has one part and writes
`shared/menu_background.png`. Both sheets use `pixel` mode at scale 1.
The colors and shapes follow `assets/examples/shared`. The games keep loading
`assets/examples/` until the migration milestone.

The menu background sheet is long because the checkerboard is one 32x32 rect per
slate cell. The rest is a deep base, the arena circles and rings, eight slate
spokes, four cyan spokes, four corner marks, and two borders.

`pack.json` lists the palette, the atlas settings, and every sheet:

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
    "shared/menu_background.vec.json"
  ]
}
```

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

- `assets/src/examples/pack.json`, the palette, and every `.vec.json` sheet.
- `tools/assetc/main.odin` when the command itself must change.
- This guide and the commands that point at it.

Do not edit these by hand:

- `assets/vector/`: generated output. Run `make vector-assets` instead.
- `manifest.json`, the atlas, and the PNGs: all are build output.
- `assets/examples/`: the legacy pack still serves the games. Leave it alone
  until the migration milestone.

`assets/vector/report.json` is a local build log. The build writes it, the check
ignores it, and `.gitignore` keeps it out of the repository. The manifest holds
the sha256 for every checked-in file, so the report adds nothing to a commit.

After a source change, run `make vector-assets`. Use `make preview-vector` to
look at the result before a commit.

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

## Legacy pack

`assets/vector/` is the built pack from `assets/src/examples`. The games still
load `assets/examples/` until the later migration milestone. `make gate` runs
`make check-vector`, so a missing or altered pack file fails the gate.

The build is deterministic. A second `make vector-assets` leaves the pack bytes
unchanged. `assets/vector/manifest.json` records a sha256 for every committed
file, and `bin/assetc check --pack assets/vector` verifies them.

The checked-in source is the JSON. A temporary helper outside the repository
produced the repeated rows. Do not add a generator script for it. Edit the
`.vec.json` files and rebuild instead.
