# Bullet heaven

One player, auto-fire, 1000 pooled enemies, XP gems, one upgrade choice, and one
win or lose state.

## Controls

- `WASD`, the arrow keys, the left stick, or the D-pad move. Firing is automatic.
- Level up: pick Damage, Fire rate, or Move speed. `A` confirms the focused choice.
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

## Particles

The world records one hit event for each damaging hit and one death event for
each kill. It keeps them in a 64-event ring, so a heavy frame drops extra events
instead of growing memory.

The scene drains that ring each frame and spawns from two
`engine.Particle_Emitter` values into one `engine.Particle_Pool`:

- Hit: 3 particles, yellow to orange, 0.16 to 0.3 s.
- Death: 12 particles, orange to red, 0.3 to 0.6 s.

The pool is allocated from the scene allocator and destroyed with the scene. It
holds at most 1024 live particles. `particle_emitter_burst` stops at the cap, so
a large swarm cannot grow the pool. The scene draws the pool with
`particle_pool_draw` from the atlas `particle` tile. If the atlas or that tile is
missing, it draws the same particles as shrinking circles.

Sprites come from `assets/examples/pack/sprites/atlas.png` as the `player`, `enemy`,
`shot`, `gem`, and `particle` tiles. The shared arena background is drawn first,
then the atlas tiles. The scene plays `pickup.wav`,
`hit.wav`, and `explosion.wav` at most one per frame, rate limited so a swarm
cannot flood the mixer. It has its own `audio/music/bullet_heaven.ogg` loop. Missing
art or audio falls back to circles and silence.

## Files

| File | Role |
|---|---|
| `bullet_heaven_scene.odin` | Input, drawing, HUD, particle pool, upgrade and end panels |
| `bullet_heaven_world.odin` | Pools, movement, hits, effects, gems, XP, win state |
| `bullet_heaven_test.odin` | Hit, death, and particle cap checks |

The world reads no input and draws nothing, so the headless test drives it.

## Test

`bullet_heaven_spawns_hits_and_culls` checks:

- a partial hit leaves the enemy alive;
- a lethal hit removes it and drops one gem;
- a projectile removes the enemy it overlaps;
- a 200-enemy batch can be culled.

`bullet_heaven_hits_and_deaths_spawn_bounded_particles` checks:

- a hit spawns a particle burst;
- a death spawns a larger burst;
- the pool never passes 1024 particles;
- every particle has a finite position after one update.

## Pressure report

| Measure | Result |
|---|---|
| Enemies | 1000 live, pool capacity 1024 |
| Projectiles | up to 6 live, pool capacity 512 |
| Gems | up to ~120 live, pool capacity 1024 |
| Particles | cap 1024; 169 live at the busiest sample |
| Particle update | about 0.027 ms per frame at 1024 particles |
| Batch draw calls | 3 (background, atlas, arena outline) |
| Batch vertices | about 6.5k with 1000 enemies |
| Frame time | 16.1 to 16.9 ms, capped at 60 fps |
| Update cost | about 0.4 ms for 1000 enemies in `bullet_heaven_thousand_enemies_update_under_budget` |

The dev machine caps at 60 fps, so the frame time is a cap, not a headroom
measure. The atlas path submits six vertices per enemy instead of the
six-segment circle fan. The CPU cost is the per-frame spatial hash rebuild and
the pool iteration.

The particle update is one linear pass over the live pool. The debug test runner
measured 0.027 ms for a full 1024-particle pool. In the 300-frame scenario run
the once-per-second log peaked at 169 live particles, well under the cap.

## Draw totals

`draw_get_state` reports only the batch that has not flushed yet. The engine now
exposes `draw_get_frame_state`, which includes flushed batches. Bunnymark
reports both values. This page and the debug overlay still label the
`draw_get_state` values "batch", so the two totals are not confused.
