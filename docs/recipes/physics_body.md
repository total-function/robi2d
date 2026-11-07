# Physics body recipe

Goal: make a solver and add one body to it.

Bodies are built from particles, so create the solver first. Call
`physics_world_step` from `scene_fixed_update`, not once per draw.

```odin
solver: Physics_World
physics_world_init(&solver)
defer physics_world_destroy(&solver)
solver.gravity = {0, 300}
rope := physics_soft_add_rope(&solver, {0, 0}, {0, 30}, 3, true)
```

Add a blob with `physics_soft_add_blob(&solver, center, radius, segment_count)`,
a cloth with `physics_soft_add_cloth`, or a single point with
`physics_soft_add_point`. The returned `Soft_Body_Handle` is stable until body
removal; use `physics_soft_get` to read its particle range.

Source: `engine/physics_soft_test.odin` (`xpbd_rope_hangs_under_gravity`) and
`game/game_test/physics_scene.odin` (`physics_scene_fixed_update`).
