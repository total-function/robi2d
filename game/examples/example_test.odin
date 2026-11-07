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
trials_bike_settles_on_the_course :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	contacts_seen := false
	for _ in 0 ..< 180 {
		trials_world_step(&world, 1.0 / 60.0, 0, 0)
		if trials_world_contacts(&world) > 0 {
			contacts_seen = true
		}
	}

	center := trials_world_center(&world)
	testing.expect(t, center.x == center.x && center.y == center.y, "no NaN")
	testing.expectf(t, center.y < 700, "the bike rests on the course: %v", center)
	testing.expect(t, contacts_seen, "the wheels touch the course")

	rear, rear_found := engine.physics_rigid_get(&world.world, world.rear_wheel)
	front, front_found := engine.physics_rigid_get(&world.world, world.front_wheel)
	testing.expect(t, rear_found && front_found)
	if rear_found {
		testing.expectf(t, abs(rear.position.y - 624) < 8, "rear wheel rest: %v", rear.position.y)
	}
	if front_found {
		testing.expectf(
			t,
			abs(front.position.y - 624) < 8,
			"front wheel rest: %v",
			front.position.y,
		)
	}
}

@(test)
trials_reset_restores_bike_and_timer :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	for _ in 0 ..< 30 {
		trials_world_step(&world, 1.0 / 60.0, 1, 0)
	}
	testing.expect(t, world.timer > 0)

	trials_world_reset(&world)
	testing.expect_value(t, world.timer, 0)
	testing.expect(t, !world.finished)
	center := trials_world_center(&world)
	testing.expectf(
		t,
		abs(center.x - TRIALS_SPAWN.x) < 0.5 && abs(center.y - TRIALS_SPAWN.y) < 0.5,
		"reset returns the bike to spawn: %v",
		center,
	)
}

@(test)
trials_bike_drives_over_the_course :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	for _ in 0 ..< 3600 {
		trials_world_step(&world, 1.0 / 60.0, 1, 0)
		if world.finished {
			break
		}
	}

	center := trials_world_center(&world)
	testing.expectf(t, world.finished, "the bike must reach the finish: %v", center)
	testing.expect(t, center.y == center.y, "the bike stays finite")
}

@(test)
trials_lean_changes_pitch :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	for _ in 0 ..< 120 {
		trials_world_step(&world, 1.0 / 60.0, 0, 0)
	}
	testing.expect(t, abs(trials_world_rotation(&world)) < 0.25, "the bike starts near level")

	for _ in 0 ..< 60 {
		trials_world_step(&world, 1.0 / 60.0, 0, -1)
	}
	testing.expectf(
		t,
		trials_world_rotation(&world) < -0.08,
		"lean back pitches the bike up: %.3f",
		trials_world_rotation(&world),
	)

	trials_world_reset(&world)
	for _ in 0 ..< 120 {
		trials_world_step(&world, 1.0 / 60.0, 0, 0)
	}
	for _ in 0 ..< 60 {
		trials_world_step(&world, 1.0 / 60.0, 0, 1)
	}
	testing.expectf(
		t,
		trials_world_rotation(&world) > 0.08,
		"lean forward pitches the bike down: %.3f",
		trials_world_rotation(&world),
	)
}

@(test)
trials_brake_slows_the_bike :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	for _ in 0 ..< 150 {
		trials_world_step(&world, 1.0 / 60.0, 1, 0)
	}
	speed_before := trials_world_speed(&world)
	testing.expectf(t, speed_before > 80, "the bike must be moving: %.0f", speed_before)

	for _ in 0 ..< 90 {
		trials_world_step(&world, 1.0 / 60.0, -1, 0)
	}
	speed_after := trials_world_speed(&world)
	testing.expectf(
		t,
		speed_after < speed_before - 40,
		"braking must slow the bike: %.0f -> %.0f",
		speed_before,
		speed_after,
	)
}

@(test)
trials_suspension_travels :: proc(t: ^testing.T) {
	world: Trials_World
	trials_world_init(&world, context.allocator)
	defer trials_world_destroy(&world)

	for _ in 0 ..< 180 {
		trials_world_step(&world, 1.0 / 60.0, 0, 0)
	}
	rest_travel := trials_world_rear_travel(&world)
	testing.expectf(
		t,
		rest_travel < TRIALS_REAR_REST,
		"the spring compresses under the bike: %.1f",
		rest_travel,
	)

	minimum := rest_travel
	maximum := rest_travel
	for _ in 0 ..< 600 {
		trials_world_step(&world, 1.0 / 60.0, 1, 0)
		travel := trials_world_rear_travel(&world)
		minimum = min(minimum, travel)
		maximum = max(maximum, travel)
	}

	testing.expectf(t, maximum - minimum > 0.5, "suspension travels: %.1f", maximum - minimum)
	testing.expectf(
		t,
		minimum >= TRIALS_TRAVEL_MIN - 2 && maximum <= TRIALS_TRAVEL_MAX + 2,
		"travel stays in range: %.1f..%.1f",
		minimum,
		maximum,
	)
}

@(test)
example_asset_bytes_has_every_asset :: proc(t: ^testing.T) {
	paths := []string {
		EXAMPLE_SHARED_ATLAS_IMAGE,
		EXAMPLE_SHARED_ATLAS_DESCRIPTOR,
		EXAMPLE_SHARED_UI_IMAGE,
		EXAMPLE_SHARED_UI_DESCRIPTOR,
		EXAMPLE_SHARED_BACKGROUND,
		EXAMPLE_LAUNCHER_MUSIC,
		EXAMPLE_BULLET_HEAVEN_MUSIC,
		EXAMPLE_AUTO_CHESS_MUSIC,
		EXAMPLE_TRIALS_MUSIC,
		EXAMPLE_FACTORY_MUSIC,
		EXAMPLE_RTS_MUSIC,
		EXAMPLE_COLONY_MUSIC,
		EXAMPLE_FOUR_X_MUSIC,
		EXAMPLE_BUNNYMARK_MUSIC,
		EXAMPLE_SFX_CLICK,
		EXAMPLE_SFX_PICKUP,
		EXAMPLE_SFX_HIT,
		EXAMPLE_SFX_EXPLOSION,
		EXAMPLE_TRIALS_ATLAS_IMAGE,
		EXAMPLE_TRIALS_ATLAS_DESCRIPTOR,
		EXAMPLE_BULLET_HEAVEN_ATLAS_IMAGE,
		EXAMPLE_BULLET_HEAVEN_ATLAS_DESCRIPTOR,
		EXAMPLE_BUNNYMARK_BUNNY,
	}

	for path in paths {
		bytes, found := example_asset_bytes(path)
		testing.expectf(t, found, "asset is embedded: %s", path)
		testing.expectf(t, len(bytes) > 0, "asset is not empty: %s", path)
	}
}
