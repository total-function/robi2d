# Bullet heaven

One player, auto-fire, 1000 pooled enemies, XP gems, one upgrade choice, and one
win or lose state.

## Controls

- `WASD` or the arrow keys move. Firing is automatic.
- Level up: pick Damage, Fire rate, or Move speed.
- `P` or `Escape` pauses. `F3` shows the debug overlay.

## Loop

1. The player moves inside a 1280x720 arena.
2. The spawner keeps 1000 live enemies. They enter on a ring outside the screen
   and steer toward the player.
3. Auto-fire targets the nearest enemy in a 420 px box. A shot pierces three
   enemies.
4. Dead enemies drop XP gems. Gems inside 190 px fly to the player and are
   picked up at 34 px.
5. Enough XP opens one upgrade choice. The world stops until you pick.
6. Survive 60 seconds to win. Zero HP loses.

Every enemy, projectile, and gem is an `engine.Object_Pool` value. The enemy
positions go into a `Spatial_Hash` each frame, and shots query that hash for
hits.

Sprites come from `assets/examples/bullet_heaven/atlas.png`. The shared arena
background is drawn first, then the atlas tiles. The scene plays `pickup.wav`,
`hit.wav`, and `explosion.wav` at most one per frame, rate limited so a swarm
cannot flood the mixer. It has its own `bullet_heaven/music.ogg` loop. Missing
art or audio falls back to circles and silence.

## Files

| File | Role |
|---|---|
| `bullet_heaven_scene.odin` | Input, drawing, HUD, upgrade and end panels |
| `bullet_heaven_world.odin` | Pools, movement, hits, gems, XP, win state |

The world reads no input and draws nothing, so the headless test drives it.

## Test

`bullet_heaven_spawns_hits_and_culls` checks:

- a partial hit leaves the enemy alive;
- a lethal hit removes it and drops one gem;
- a projectile removes the enemy it overlaps;
- a 200-enemy batch can be culled.

## Pressure report

| Measure | Result |
|---|---|
| Enemies | 1000 live, pool capacity 1024 |
| Projectiles | up to 6 live, pool capacity 512 |
| Gems | up to ~120 live, pool capacity 1024 |
| Batch draw calls | 3 (background, atlas, arena outline) |
| Batch vertices | about 6.5k with 1000 enemies |
| Frame time | 16.1 to 16.9 ms, capped at 60 fps |

The dev machine caps at 60 fps, so the frame time is a cap, not a headroom
measure. The atlas path submits six vertices per enemy instead of the
six-segment circle fan. The CPU cost is the per-frame spatial hash rebuild and
the pool iteration.

## Wall

`draw_get_state` reports only the batch that has not flushed yet. The counts are
correct while one frame stays under the vertex buffer. A frame that flushes
loses the earlier totals. The page and the debug overlay label the values
"batch" for this reason. See the backlog entry for per-frame draw totals.
