#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
examples_register_every_scene :: proc(t: ^testing.T) {
	data: Example_Data
	engine.scene_manager_init(&data.scene_manager, &data, context.allocator)
	defer engine.scene_manager_destroy(&data.scene_manager)

	example_register_scenes(&data.scene_manager)

	for id in Example_Id {
		scene, found := data.scene_manager.scene_map[id]
		testing.expectf(t, found, "scene %v is registered", id)
		if !found {
			continue
		}
		testing.expectf(t, scene.scene_init != nil, "%v scene_init", id)
		testing.expectf(t, scene.scene_update != nil, "%v scene_update", id)
		testing.expectf(t, scene.scene_draw != nil, "%v scene_draw", id)
		testing.expectf(t, scene.scene_destroy != nil, "%v scene_destroy", id)
	}
}

@(test)
bullet_heaven_spawns_hits_and_culls :: proc(t: ^testing.T) {
	world: Bullet_Heaven_World
	bh_world_init(&world, context.allocator, 3)
	defer bh_world_destroy(&world)

	engine.object_pool_clear(&world.enemies)
	engine.object_pool_clear(&world.gems)

	handle, added := bh_world_add_enemy(&world, {100, 0}, 10)
	testing.expect(t, added)
	testing.expect_value(t, engine.object_pool_len(world.enemies), 1)

	testing.expect(t, !bh_world_damage_enemy(&world, handle, 5), "partial hit must not kill")
	testing.expect_value(t, engine.object_pool_len(world.enemies), 1)

	testing.expect(t, bh_world_damage_enemy(&world, handle, 5), "lethal hit must kill")
	testing.expect_value(t, engine.object_pool_len(world.enemies), 0)
	testing.expect_value(t, engine.object_pool_len(world.gems), 1)

	// A projectile pierces the enemy it overlaps.
	engine.object_pool_clear(&world.enemies)
	engine.object_pool_clear(&world.gems)
	target, _ := bh_world_add_enemy(&world, {60, 0}, 5)
	bh_world_add_projectile(&world, {30, 0}, {600, 0}, 10)
	bh_world_rebuild_hash(&world)
	bh_world_move_projectiles(&world, 0.05)
	testing.expect(
		t,
		!engine.object_pool_is_valid(&world.enemies, target),
		"hit removes the enemy",
	)
	testing.expect_value(t, engine.object_pool_len(world.enemies), 0)
	testing.expect_value(t, engine.object_pool_len(world.gems), 1)

	// Add and cull a larger batch.
	bh_world_spawn_enemies(&world, 200)
	testing.expect(t, engine.object_pool_len(world.enemies) > 0)
	engine.object_pool_clear(&world.enemies)
	testing.expect_value(t, engine.object_pool_len(world.enemies), 0)
}

@(test)
auto_chess_same_seed_gives_same_battle :: proc(t: ^testing.T) {
	first: Auto_Chess_Rules
	second: Auto_Chess_Rules
	ac_rules_init(&first, 99)
	ac_rules_init(&second, 99)

	for rules in ([2]^Auto_Chess_Rules{&first, &second}) {
		for shop_index in 0 ..< 3 {
			testing.expect(t, ac_rules_buy(rules, shop_index), "buy must succeed")
		}
		for col in 4 ..= 6 {
			rules.selected_bench = 0
			testing.expect_value(t, ac_rules_place(rules, 4, col), AC_Place_Error.Ok)
		}
		ac_rules_start_battle(rules)
		ac_rules_resolve(rules)
	}

	testing.expect_value(t, first.phase, AC_Phase.Result)
	testing.expect_value(t, first.ticks, second.ticks)
	testing.expect_value(t, first.winner, second.winner)
	testing.expect_value(t, first.unit_count, second.unit_count)
	for index in 0 ..< first.unit_count {
		testing.expect_value(t, first.units[index].hp, second.units[index].hp)
		testing.expect_value(t, first.units[index].alive, second.units[index].alive)
	}
}

@(test)
auto_chess_checks_placement_and_bench_limits :: proc(t: ^testing.T) {
	rules: Auto_Chess_Rules
	ac_rules_init(&rules, 7)

	testing.expect_value(t, ac_rules_place(&rules, 4, 4), AC_Place_Error.No_Selection)

	rules.gold = 100
	for rules.bench_count < AC_BENCH_SIZE {
		testing.expect(t, ac_rules_buy(&rules, 0), "bench buy until full")
		if rules.shop_sold[0] {
			ac_rules_roll_shop(&rules)
		}
	}
	testing.expect_value(t, rules.bench_count, AC_BENCH_SIZE)
	ac_rules_roll_shop(&rules)
	testing.expect(t, !ac_rules_buy(&rules, 0), "a full bench rejects a buy")

	rules.selected_bench = 0
	testing.expect_value(t, ac_rules_place(&rules, 0, 0), AC_Place_Error.Bad_Cell)
	testing.expect_value(t, ac_rules_place(&rules, 4, 0), AC_Place_Error.Ok)
	rules.selected_bench = 0
	testing.expect_value(t, ac_rules_place(&rules, 4, 0), AC_Place_Error.Occupied)
}

@(test)
bunnymark_spawns_and_culls :: proc(t: ^testing.T) {
	world: Bunnymark_World
	bunnymark_world_init(&world, context.allocator, 1)
	defer bunnymark_world_destroy(&world)

	bunnymark_world_spawn(&world, 1000)
	testing.expect_value(t, len(world.bunnies), 1000)

	bunnymark_world_update(&world, 1.0 / 60.0)
	for bunny in world.bunnies {
		testing.expect(t, bunny.position.x == bunny.position.x, "position is finite")
	}

	bunnymark_world_set_count(&world, 400)
	testing.expect_value(t, len(world.bunnies), 400)
	bunnymark_world_cull(&world, 100)
	testing.expect_value(t, len(world.bunnies), 100)
	bunnymark_world_set_count(&world, 0)
	testing.expect_value(t, len(world.bunnies), 0)

	bunnymark_world_set_count(&world, BUNNYMARK_MAX_COUNT + 5000)
	testing.expect_value(t, len(world.bunnies), BUNNYMARK_MAX_COUNT)
}

@(test)
trials_settles_on_slope_without_exploding :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	testing.expect(t, trials_world_teleport(&world, {690, 470}), "teleport onto the slope")
	for _ in 0 ..< 240 {
		trials_world_step(&world, 1.0 / 60.0, 0)
	}

	body, found := engine.xpbd_solver_get_body(&world.solver, world.wheel)
	testing.expect(t, found)
	if found {
		for index in body.particle_start ..< body.particle_start + body.particle_count {
			position := world.solver.particles[index].position
			testing.expect(t, position.x == position.x && position.y == position.y, "no NaN")
			testing.expect(t, abs(position.x) < 10000 && abs(position.y) < 10000, "no explosion")
		}
	}

	center := trials_world_center(&world)
	testing.expect(t, center.y < 700, "the blob rests on the course")
	testing.expect(t, trials_world_contacts(&world) > 0, "the blob touches solid tiles")
}

@(test)
trials_reset_restores_body_and_timer :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	trials_world_teleport(&world, {400, 300})
	for _ in 0 ..< 30 {
		trials_world_step(&world, 1.0 / 60.0, 0)
	}
	testing.expect(t, world.timer > 0)

	trials_world_reset(&world)
	testing.expect_value(t, world.timer, 0)
	testing.expect(t, !world.finished)
	center := trials_world_center(&world)
	testing.expectf(
		t,
		abs(center.x - TRIALS_SPAWN.x) < 0.5 && abs(center.y - TRIALS_SPAWN.y) < 0.5,
		"reset returns the blob to spawn: %v",
		center,
	)
}

@(test)
trials_wheel_drives_over_the_hill :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	testing.expect(t, trials_world_teleport(&world, {650, 560}), "place before the hill")
	for _ in 0 ..< 3600 {
		trials_world_step(&world, 1.0 / 60.0, 1)
		if world.finished {
			break
		}
	}

	center := trials_world_center(&world)
	testing.expectf(t, world.finished, "the wheel must reach the finish: %v", center)
	testing.expect(t, center.y == center.y, "the wheel stays finite")
}
