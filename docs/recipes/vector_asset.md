# Vector asset recipe

Result: one sprite in the shared atlas and one standalone PNG, both built from
text and checked by the pack.

A `.vec.json` sheet holds parts. A part is a size, a pivot, and a list of
shapes. A part with no `output` joins the pack atlas. A sheet with `output`
writes one image and must hold exactly one part. Shapes paint in order, so the
last shape sits on top.

Every step runs from the repo root.

## 1. Add the atlas sprite

Add one part object inside `parts` in
`assets/examples/source/sprites/ui.vec.json`. The sheet style is
`{"mode": "pixel", "scale": 1}`, so the part snaps to palette colors.

```json
{
  "name": "coin",
  "size": [16, 16],
  "pivot": [8, 8],
  "shapes": [
    {"type": "circle", "cx": 8, "cy": 8, "r": 7, "fill": "palette:yellow"},
    {"type": "circle", "cx": 8, "cy": 8, "r": 4, "fill": "palette:ink"},
    {"type": "rect", "x": 7, "y": 3, "w": 2, "h": 2, "fill": "palette:white"}
  ]
}
```

`size` is in shape units. `pivot` is the anchor the atlas descriptor records,
so a centered pivot for a 16 by 16 part is `[8, 8]`. `palette:yellow` is a color
name from `palette.json`.

The shared atlas sheet is already listed in `pack.json`, so this part needs no
other entry. Do not add a second sheet for it.

## 2. Add the standalone image

Create `assets/examples/source/sprites/logo.vec.json`. A sheet with `output` writes
one PNG and cannot share the atlas.

```json
{
  "version": 1,
  "name": "logo",
  "output": "sprites/logo.png",
  "style": {"mode": "smooth", "scale": 2},
  "parts": [
    {
      "name": "logo",
      "size": [32, 16],
      "shapes": [
        {"type": "rect", "x": 0, "y": 0, "w": 32, "h": 16, "fill": "palette:ink"},
        {"type": "rect", "x": 2, "y": 2, "w": 28, "h": 12, "fill": "palette:yellow"}
      ]
    }
  ]
}
```

`output` is pack-relative. The build writes `assets/examples/pack/sprites/logo.png`.
`smooth` keeps anti-aliased alpha. `scale` 2 doubles the part before the
rasterizer runs.

## 3. List the new sheet

Add the standalone sheet to `sheets` in `assets/examples/source/pack.json`:

```json
"sheets": [
  "sprites/ui.vec.json",
  "sprites/menu_background.vec.json",
  "sprites/hero.vec.json",
  "sprites/bullet_heaven.vec.json",
  "sprites/trials.vec.json",
  "sprites/bunny.vec.json",
  "sprites/logo.vec.json"
]
```

A sheet that is not listed in `pack.json` is never built. A listed sheet must
exist. Keep every existing entry when you append the new one.

## 4. Build the pack

```sh
make assets
```

The target builds `bin/assetc`, writes a temp pack, checks it, then replaces
`assets/examples/pack/`. The atlas gains the `coin` tile. `sprites/logo.png` appears
as a new file.

## 5. Check the pack

```sh
make check-assets
```

`make assets` parses the source and checks the new pack. `make check-assets`
checks the built pack under `assets/examples/pack/`; it does not read the source
tree. Run `make assets` to see a source edit, or `make check-assets-repro` to
prove the built pack matches the source.

## 6. Preview the result

```sh
make preview
```

Open `shots/assets/sprites.png`. Look for these things:

- The new `coin` cell sits on a checkerboard with a cross at its pivot.
- The `coin` colors are palette colors, not blended in-between colors.
- The new `sprites/logo.png` cell shows the smooth image at its own size.
- The palette strip at the bottom still holds every color.

Open `shots/assets/preview.json`. The entry for `coin` has four fields:

| Field | Meaning |
|---|---|
| `rect` | The cell rect in `sprites.png` |
| `source` | The source image, here `sprites/atlas.png` |
| `source_rect` | The tile rect in the atlas |
| `pivot` | The tile origin in atlas pixels. Only an atlas tile has it |

Read `source_rect` when you need the atlas tile. The numbers come from the
packer, so do not copy them from this page.

The atlas image is `assets/examples/pack/sprites/atlas.png`. The standalone image is
`assets/examples/pack/sprites/logo.png`. Do not edit either file.

## Common errors

| Diagnostic | Cause | Fix |
|---|---|---|
| `unknown field "fill2"` | A key is misspelled | Use a key from the shape table in `docs/guides/vector_assets.md` |
| `unknown color or palette reference` | The name is not in `palette.json` | Add the color, or use `#RRGGBB` |
| `size must hold two finite non-negative numbers no larger than 4096` | The part is too large | Shrink the part or lower `style.scale` |
| `an output sheet must have exactly one part` | A sheet with `output` holds two parts | Split it into two sheets |
| `part name "coin" appears in more than one atlas sheet` | Two atlas sheets use one part name | Rename one part |
| `atlas entries do not fit in the maximum atlas size` | The atlas is full | Raise `atlas.max_width` or shrink a part |

After a fix, run `make assets` again. Then run `make preview` and look at the
cell.

## See also

- [`docs/guides/vector_assets.md`](../guides/vector_assets.md): shapes, fills,
  strokes, transforms, and pixel art notes.
- [`docs/guides/asset_workflow.md`](../guides/asset_workflow.md): the full
  build, check, preview, and repair loop.
- [`docs/recipes/rig.md`](rig.md): bind these parts to bones.
- [`docs/schemas/vec.schema.json`](../schemas/vec.schema.json): the vector
  schema.
