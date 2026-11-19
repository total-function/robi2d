# game_test asset pack

Original, procedural assets for the `game_test` demo. `bin/assetc` generates
this pack from the text sources in `assets/game_test/source/`. The demo loads it
with `#load`, so the bytes are embedded at build time. This pack is separate
from `assets/examples/`; the two packs do not share art.

All art is procedural. No image generation model and no third-party asset pack
is used. The music and rigs live in the examples pack; this pack holds sprites
only.

## Layout

```text
assets/game_test/pack/
  README.md                  # kept by the build
  manifest.json
  palette.json
  sprites/
    atlas.png + atlas.json   # demo tiles and animation frames
    tileset_path.png         # 64x64 dual-grid path tileset (sixteen 16x16 cells)
```

`make assets` builds this pack together with the examples pack. `make
check-assets` and `make check-assets-repro` cover both. This pack has no audio,
so its manifest records no SoundFont.

The atlas descriptor holds tiles but no animation entries. The demo builds its
named animations from the frame tiles at load time; see
`game/game_test/atlas_animations.odin`.

`tileset_path.png` is the dual-grid ground. Each cell follows the 4-bit corner
mask, with ragged edges and speckled color to keep the ground irregular.

Do not edit the generated files. Change `assets/game_test/source/` and run
`make assets`. The build preserves this `README.md`.
