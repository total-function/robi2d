# Rig recipe

Result: one compiled rig in the pack, with bones, slots, and a looping wave
animation, checked and previewed before a commit.

A rig binds parts from an atlas sheet to bones and adds animations. The source
is `sprites/hero.rig.json` under the pack source. `assetc` resolves names to
indices and writes the compiled rig in the pack. The engine loads those bytes;
it never reads the source file.

## 1. Start from an atlas sheet

The rig `art` field names a sheet in the same pack. That sheet must have no
`output`, so its parts get atlas tiles. A sheet with `output` writes its own
image and has no tiles to bind.

```json
"art": "sprites/hero.vec.json"
```

`sprites/hero.vec.json` is listed in `sheets` in `pack.json` and has no `output`.
If you add a new art sheet, list it in `sheets` first and run `make assets`.

## 2. Write the rig source

Create `assets/examples/source/sprites/hero.rig.json`. Every path is pack-relative.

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
      "duration": 1.0,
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
      "events": [{"time": 0.5, "name": "swish"}]
    }
  }
}
```

Key rules:

- `version`, `name`, `art`, `output`, and `bones` are required.
- A bone with no `parent` is a root. Several roots are valid.
- A slot binds one `part` from the art sheet to one `bone`. `z` is the integer
  draw order, low first.
- `offset` is in pixels and `rotate` is in degrees. A key `time` is in seconds
  and must lie in `[0, duration]`.
- The compiled rig sorts tracks by bone index and keys by time.
- The rig may use the same pack-relative path for source and output, because
  the source tree and the built pack are separate.

A part binds to one bone. There are no skins, attachment swapping, or mesh
deformation. A scene can aim a two-bone chain with `skeleton_ik_two_bone`; see
[`skeleton.md`](skeleton.md).

## 3. List the rig in the pack

Add the source path to `rigs` in `assets/examples/source/pack.json`:

```json
"rigs": [
  "sprites/hero.rig.json"
]
```

`rigs` is optional. A rig that is not listed is never compiled.

## 4. Build the pack

```sh
make assets
```

The compiled rig lands at its `output` path, `assets/examples/pack/sprites/hero.rig.json`.
`manifest.json` lists it with `"type": "json"`. The compiled file replaces names
with indices and records each slot tile as an atlas rect plus an origin.

Do not edit `assets/examples/pack/sprites/hero.rig.json`. It is generated output.

## 5. Preview the rig

```sh
make preview
```

The pose sheet is `shots/assets/<rig name>_poses.png`, here
`shots/assets/hero_poses.png`. The name comes from the rig `name`, not from the
source file name.

`make preview` also writes one strip per animation,
`shots/assets/<rig>_<animation>_strip.png`. The wave strip is
`shots/assets/hero_wave_strip.png`. It holds 12 frames across the full
animation, so you can see the motion leave the start pose and return.

The pose sheet is a strip of five poses from the first animation, left to right
on a dark background. If the first animation moves a part, look for these
things:

- The arm rotates around the shoulder, not around the image center.
- Every part is present at every pose, with no missing tile.
- The body and arm keep the intended draw order.
- The animation returns to its start pose at the last frame.

The per-animation strips show all the motion. For the hero rig, open
`hero_idle_strip.png`, `hero_walk_strip.png`, `hero_slash_strip.png`, and
`hero_wave_strip.png`.

A missing atlas or a bad compiled rig becomes a report error. The sprite sheet
and `preview.json` are written first. A bad rig stops the rig and audio
previews, so fix the rig and run `make preview` again.

## 6. Check the pack

```sh
make check-assets
```

The check parses every compiled rig with the same parser the runtime uses. It
reports bad bone indices, bad tile rects, unsorted keys, key times outside the
duration, and unknown fields. A pack with no rigs also passes.

## 7. Load and play it

The compiled rig holds an `atlas` field for the preview and for a reader. The
runtime does not load that image. In a game, embed the rig and its atlas with
`#load`, then call `skeleton_load_from_bytes`, `skeleton_play`,
`skeleton_update`, and `skeleton_draw`.

The full path is in [`docs/recipes/skeleton.md`](skeleton.md), including event
polling and the draw order.

## See also

- [`docs/guides/vector_assets.md`](../guides/vector_assets.md): rig source
  rules, the compiled format, and the atlas fields.
- [`docs/guides/asset_workflow.md`](../guides/asset_workflow.md): the full
  build, check, preview, and repair loop.
- [`docs/schemas/rig.schema.json`](../schemas/rig.schema.json): the rig schema.
