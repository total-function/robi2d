# Physics body recipe

Goal: make a solver and add one body to it.

Bodies are built from particles, so create the solver first. Call
`xpbd_solver_step` from `scene_fixed_update`, not once per draw.

```odin
solver: XPBD_Solver
xpbd_solver_init(&solver)
defer xpbd_solver_destroy(&solver)
solver.gravity = {0, 300}
rope := xpbd_body_add_rope(&solver, {0, 0}, {0, 30}, 3, true)
```

Add a blob with `xpbd_body_add_blob(&solver, center, radius, segment_count)`,
a cloth with `xpbd_body_add_cloth`, or a single point with
`xpbd_body_add_point`. The returned `XPBD_Body_Handle` is stable until body
removal; use `xpbd_solver_get_body` to read its particle range.

Source: `engine/xpbd_test.odin` (`xpbd_rope_hangs_under_gravity`) and
`game/game_test/physics_scene.odin` (`physics_scene_fixed_update`).
