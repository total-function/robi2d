# Examples vector source pack

The source for `assets/vector`. The build renders the PNG files and writes the
manifest from this text. Do not edit `assets/vector` by hand.

## Layout

```text
assets/src/examples/
  pack.json                   # palette, atlas, and sheet list
  palette.json                # copy of assets/examples/shared/palette.json
  shared/
    atlas.vec.json            # logo, play, gear, close, speaker, bug, home,
                              # refresh, and badge
    menu_background.vec.json  # one 1280x720 arena image
```

The atlas sheet writes `shared/atlas.png` and `shared/atlas.json`. The
background sheet writes `shared/menu_background.png`. Both use `pixel` mode at
scale 1. The atlas is 196x52 with padding 2.

## Build and check

```sh
make vector-assets   # build assets/vector, then check it
make check-vector    # check the checked-in pack
make preview-vector  # write shots/assets/vector/sprites.png
```

`make gate` runs `make check-vector`.

## Palette

`palette.json` is the same file as `assets/examples/shared/palette.json` and
holds the single palette. A shape uses `palette:name` or a hex color. Do not add
a color that the legacy palette does not have.

## Generated files

`assets/vector/manifest.json` records a sha256 for every checked-in file. The
build also writes `assets/vector/report.json`, which is a local log and is
ignored by git.

The games still load `assets/examples/` until the migration milestone. This pack
is the replacement source for that later step.
