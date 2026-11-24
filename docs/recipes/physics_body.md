# Physics body recipe

Goal: make a physics world and add one soft body to it.

Bodies are built from particles, so create the world first. Call
`physics_world_step` from `scene_fixed_update`, not once per draw. The step
also runs the contact passes and any rigid bodies in the same world.

```odin
world: Physics_World
physics_world_init(&world)
defer physics_world_destroy(&world)
world.gravity = {0, 300}
rope := physics_soft_add_rope(&world, {0, 0}, {0, 30}, 3, .Pinned)
```

Add a blob with `physics_soft_add_blob(&world, center, radius, segment_count)`,
a cloth with `physics_soft_add_cloth`, or a single point with
`physics_soft_add_point`. The returned `Soft_Body_Handle` is stable until body
removal; use `physics_soft_get` to read its particle range.

Source: `engine/physics_soft_test.odin` (`xpbd_rope_hangs_under_gravity`) and
`game/game_test/physics_scene.odin` (`physics_scene_fixed_update`).
