#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

@(private)
td_test_spawn_group :: proc(world: ^Td_World, count: int, wave := 1) -> int {
	spawned := 0
	for spawned < count {
		kind := spawned % 6 == 5 ? Td_Enemy_Kind.Brute : Td_Enemy_Kind.Runner
		_, ok := td_world_spawn_enemy(world, kind, wave)
		if !ok {
			break
		}
		spawned += 1
	}
	return spawned
}

@(test)
tower_defense_fifty_enemies_path_through_a_maze_under_budget :: proc(t: ^testing.T) {
	// Given a snake maze and fifty enemies at the entrance
	world: Td_World
	td_world_init(&world, context.allocator)
	defer td_world_destroy(&world)
	td_world_build_demo_walls(&world)
	spawned := td_test_spawn_group(&world, TD_PEAK_ENEMIES, TD_MAX_WAVES)
	testing.expect_value(t, spawned, TD_PEAK_ENEMIES)
	entrance_distance, entrance_found := engine.pathfinding_flow_field_distance(
		world.field,
		TD_ENTRANCE,
	)
	testing.expect(t, entrance_found, "the entrance must reach the exit")
	field_builds_before := world.field_builds

	// When the group runs for two simulated seconds
	steps := 120
	start := time.tick_now()
	for _ in 0 ..< steps {
		td_world_step(&world, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(steps)

	// Then no enemy leaked, the group still shares one field, and the head of
	// the group is closer to the exit
	testing.expect_value(t, int(engine.object_pool_len(world.enemies)), TD_PEAK_ENEMIES)
	testing.expect_value(t, world.field_builds, field_builds_before)
	closest := entrance_distance
	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, _, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		tile := td_world_tile_at(&world, enemy.position)
		distance, found := engine.pathfinding_flow_field_distance(world.field, tile)
		testing.expect(t, found, "every enemy must stand on a reachable tile")
		if found && distance < closest {
			closest = distance
		}
	}
	testing.expectf(
		t,
		closest <= entrance_distance - 2,
		"the group must move toward the exit: %d -> %d",
		entrance_distance,
		closest,
	)

	// And one fixed step stays under the 4 ms tower defense budget
	testing.expectf(t, average_ms < 4.0, "tower defense step: %.4f ms", average_ms)
}

@(test)
tower_defense_towers_acquire_and_damage_targets :: proc(t: ^testing.T) {
	// Given one rapid tower beside the open entrance path
	world: Td_World
	td_world_init(&world, context.allocator)
	defer td_world_destroy(&world)
	world.gold = 1000
	result := td_world_build(&world, {2, 9}, .Rapid)
	testing.expect_value(t, result, Td_Build_Result.Ok)
	enemy_handle, spawned := td_world_spawn_enemy(&world, .Runner, 1)
	testing.expect(t, spawned)
	enemy, found := engine.object_pool_get(&world.enemies, enemy_handle)
	testing.expect(t, found)
	max_hp := enemy.max_hp

	// When the enemy walks past the tower
	damaged := false
	removed := false
	for _ in 0 ..< 240 {
		td_world_step(&world, 1.0 / 60.0)
		target, target_found := engine.object_pool_get(&world.enemies, enemy_handle)
		if !target_found {
			removed = true
			break
		}
		if target.hp < max_hp {
			damaged = true
		}
	}

	// Then the tower hit and killed it, and the kill paid gold
	testing.expect(t, damaged || removed, "the tower must damage the enemy")
	testing.expect(t, world.kills > 0, "the rapid tower must kill the runner")
	testing.expectf(t, world.gold > 1000 - td_build_cost(.Rapid), "kill gold: %d", world.gold)
}

@(test)
tower_defense_group_shares_one_flow_field :: proc(t: ^testing.T) {
	// Given a maze and fifty enemies
	world: Td_World
	td_world_init(&world, context.allocator)
	defer td_world_destroy(&world)
	td_world_build_demo_walls(&world)
	spawned := td_test_spawn_group(&world, TD_PEAK_ENEMIES)
	testing.expect_value(t, spawned, TD_PEAK_ENEMIES)
	builds_before := world.field_builds

	// When the group steps forward
	for _ in 0 ..< 30 {
		td_world_step(&world, 1.0 / 60.0)
	}

	// Then no step rebuilt the field for an enemy, and every enemy reads a
	// direction from the one shared field
	testing.expect_value(t, world.field_builds, builds_before)
	testing.expect_value(t, world.field.width, TD_GRID_SIZE)
	testing.expect_value(t, world.field.height, TD_GRID_SIZE)
	iterator := engine.object_pool_iterator_make(&world.enemies)
	for {
		enemy, _, ok := engine.object_pool_iterate(&iterator)
		if !ok {
			break
		}
		tile := td_world_tile_at(&world, enemy.position)
		_, found := engine.pathfinding_flow_field_direction(world.field, tile)
		testing.expect(t, found || tile == TD_EXIT, "the shared field must route the enemy")
	}
}

@(test)
tower_defense_save_round_trip_restores_maze_towers_and_wave :: proc(t: ^testing.T) {
	// Given a built maze at wave four with a spent economy
	world: Td_World
	td_world_init(&world, context.allocator)
	defer td_world_destroy(&world)
	td_world_build_demo(&world)
	world.wave = 4
	world.waves_cleared = 3
	world.gold = 210
	world.lives = 17
	world.kills = 42
	original := td_world_save_state(&world)

	// When the version 1 payload is encoded and decoded
	bytes, encode_error := engine.save_encode(original, TD_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the save must encode")
	defer delete(bytes)

	loaded: Td_Save
	version, decode_error := engine.save_decode(bytes, &loaded, TD_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(decode_error), "the save must decode")
	testing.expect_value(t, version, u32(TD_SAVE_VERSION))

	// Then a fresh world restores the maze, the towers, and the wave
	restored: Td_World
	td_world_init(&restored, context.allocator)
	defer td_world_destroy(&restored)
	td_world_load_state(&restored, loaded)

	testing.expect_value(t, restored.wave, 4)
	testing.expect_value(t, restored.waves_cleared, 3)
	testing.expect_value(t, restored.gold, 210)
	testing.expect_value(t, restored.lives, 17)
	testing.expect_value(t, restored.kills, 42)
	testing.expect_value(t, restored.towers, world.towers)
	for y in 0 ..< TD_GRID_SIZE {
		for x in 0 ..< TD_GRID_SIZE {
			expected, _ := engine.world_map_get(&world.tile_map, {x, y})
			actual, _ := engine.world_map_get(&restored.tile_map, {x, y})
			testing.expect_value(t, actual, expected)
		}
	}
	_, reachable := engine.pathfinding_flow_field_distance(restored.field, TD_ENTRANCE)
	testing.expect(t, reachable, "the restored maze must keep a route")
}

@(test)
tower_defense_step_and_flow_field_cost_are_under_budget :: proc(t: ^testing.T) {
	// Given a maze and fifty enemies
	world: Td_World
	td_world_init(&world, context.allocator)
	defer td_world_destroy(&world)
	td_world_build_demo_walls(&world)
	_ = td_test_spawn_group(&world, TD_PEAK_ENEMIES, TD_MAX_WAVES)

	// When the flow field is rebuilt and one fixed step runs
	rebuilds := 40
	rebuild_start := time.tick_now()
	for _ in 0 ..< rebuilds {
		td_world_rebuild_field(&world)
	}
	rebuild_ms :=
		time.duration_seconds(time.tick_diff(rebuild_start, time.tick_now())) *
		1000 /
		f64(rebuilds)

	steps := 120
	step_start := time.tick_now()
	for _ in 0 ..< steps {
		td_world_step(&world, 1.0 / 60.0)
	}
	step_ms :=
		time.duration_seconds(time.tick_diff(step_start, time.tick_now())) * 1000 / f64(steps)

	// Then each cost stays under the 4 ms tower defense budget
	fmt.printfln("tower defense rebuild: %.4f ms; step: %.4f ms", rebuild_ms, step_ms)
	testing.expectf(t, rebuild_ms < 4.0, "flow field rebuild: %.4f ms", rebuild_ms)
	testing.expectf(t, step_ms < 4.0, "tower defense step: %.4f ms", step_ms)
}
