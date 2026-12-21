# Platformer

The platformer is a Wave 4a slice. It runs one 6 by 3 chunk world, collects
coins, opens a door, breaks blocks, sets a checkpoint, and reaches an exit. A
chunk that unloads keeps its edits when it comes back.

## Run

```sh
make run GAME=examples
make test-game GAME=examples
make headless GAME=examples
make play SCENARIO=platformer_cross_chunk
```

Open the scene with `--example Platformer`. The scenario fields it expects are
listed at the end of this page.

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Run | `A`, `D`, left, right | Left stick or D-pad left/right | Bottom-left buttons |
| Jump | `Space`, `W`, up | South face button or D-pad up | Bottom-right button |
| Interact | `E` | West face button | Button left of jump |
| Restart | `R` or the HUD button | Left shoulder | Restart button in the HUD |

The touch buttons are drawn in the bottom corners. A touch starts a jump or an
interact once, so holding the button does not repeat the action. The gamepad
reads all controls on the Gameplay layer, so a focused UI menu still owns input.

## Loop

The scene reads input in `scene_update` and runs physics in
`scene_fixed_update`. One fixed step moves the player, applies gravity, breaks
blocks hit from below, collects coins, checks the checkpoint and exit, moves the
enemies, and ages the dust.

The player has coyote time (a short grace period after leaving a ledge) of about
0.1 s and a jump buffer of about 0.1 s. A one-way platform is solid only when
the player falls onto it from above. The player stays inside the world bounds.

Two enemy types live on the floor chunks. The walker turns at walls and ledges.
The hopper jumps on a timer. Neither one kills the player. The slice has no
combat loop.

## Chunk edits

The world is bounded to 6 by 3 chunks, so the edit store is a fixed array of 18
entries. Each entry holds every layer of one chunk and a `saved` flag.

1. `world_map_update` drops a chunk beyond the unload ring.
2. `on_chunk_unload` copies the chunk's current tiles into the edit store.
3. The same hook removes the chunk's enemies.
4. `on_chunk_load` restores the saved tiles, or paints the base level when the
   chunk has no save.
5. The same hook spawns the chunk's enemies again.

A coin, an opened door, a broken block, and the checkpoint survive a round trip
in the tests. The checkpoint is a scene value, not a tile.

## Engine features

- `engine.World_Map(Platformer_Tile)` with 16 by 16 tile chunks and three
  layers. The world is 96 by 48 tiles.
- `world_map_update` with load ring 1 and unload ring 2.
- `world_map_render_draw_plain` for the terrain layer and the object layer.
- `world_map_render_draw_animated` for a two-frame torch tile.
- `world_map_render_draw_dual_grid` for the decoration layer. The in-code
  64 by 64 grass tileset fills the background.
- `engine.sprite_animation_state_machine` with idle, run, jump, and fall.
- `engine.Particle_Pool` and `engine.Particle_Emitter` for run, jump, and
  landing dust.
- Input actions for keyboard and gamepad, plus direct touch zones.

## The `on_chunk_unload` wall

`World_Map` had `on_chunk_load` but no unload hook. The map cleared and recycled
a dropped chunk, so the game never saw the tiles it lost. This slice needed the
hook for two jobs: save edits and despawn the chunk's enemies.

The engine now has `on_chunk_unload` and `chunk_unload_data`. The hook runs
before the chunk is cleared and removed, so the callback reads every layer
through `world_map_get`. The engine tests check that the hook fires once per
dropped chunk, skips a kept chunk, and sees the chunk's tiles.

The engine still does not store edits. The game owns the edit store, as planned.

## Art

The shared pack has no platformer sheet or tiles. The scene builds a small
texture at run time with `texture_load_from_bytes_raw`. It holds eight 16 by 16
player frames, a map tile row, and a particle block. It also builds a 64 by 64
dual-grid grass tileset. `scene_destroy` frees both textures and the atlas
entries.

The enemies are drawn as shapes. If the raw texture upload fails, the player is
drawn as a blue box and the tile layers are hidden. The state machine still
runs, so the fallback keeps the loop testable.

## Pressure report

Measured in the debug test runner on the development machine:

| Item | Result | Budget |
|---|---|---|
| One chunk paint (three layers) | 0.21 to 0.34 ms | 1 ms |
| One fixed step | 0.008 to 0.012 ms | 2 ms |
| Live enemies | 8 at most | none |
| Edit store | 18 chunks, 3 layers, 256 tiles each | none |

The chunk paint cost covers the base level fill. A real load also allocates one
chunk and its three layers.

## Tests

`game/examples/platformer_test.odin` runs headless and adds no window:

- The player walks two chunks away and returns. A collected coin, an opened
  door, a broken block, and the checkpoint are still changed.
- The unload hook saves a chunk and the load hook restores it.
- The animation state machine enters idle, run, jump, and fall.
- A one-way platform blocks a fall from above and lets a jump pass from below.
- A chunk unload removes its enemies and a reload spawns them again.
- The player holds right and reaches the exit.
- The default action map binds the gamepad stick, D-pad, face buttons, and left
  shoulder. D-pad left moves left.
- A cost report logs the chunk paint and fixed step time.

`engine/world_map_test.odin` covers the new unload hook at the engine level.

## Scenario fields

The scenario `game/examples/scenarios/platformer_cross_chunk.json` holds `D`
and one jump. It expects `final.finished` to be true. The shell trace reads these
fields from `Platformer_Scene_Data`:

| Trace field | Source |
|---|---|
| `finished` | `scene.world.finished` |
| `x`, `y` | `scene.world.player.position` |
| `score` | `scene.world.coins` |
| `count` | `scene.world.checkpoints` |
| `time` | `scene.world.elapsed` |
