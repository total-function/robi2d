# Sprite recipe

Goal: draw one sprite in world space.

Load or look up the texture first. A `Texture_Atlas_Tile` carries the source
rectangle and origin, so one atlas can hold many sprites.

```odin
engine.texture_atlas_draw_tile(shared.texture_atlas, tree_tile, {0, 0})
```

Draw between `camera_begin` and `camera_end`, so the position is in world
space. For a single texture, call
`engine.texture_draw(texture, position, origin, rotation, tint)`. To pass the
same values through one struct, use
`engine.texture_draw_with_options(texture, position, options)`. Shapes and
sprite draws have the same `engine.Draw_Options` form.

Source: `game/game_test/test_scene.odin` (`test_scene_draw`).
