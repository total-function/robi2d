#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:slice"
import "core:testing"
import "core:time"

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
bullet_heaven_thousand_enemies_update_under_budget :: proc(t: ^testing.T) {
	// Given a fresh world with its 1000 starting enemies
	world: Bullet_Heaven_World
	bh_world_init(&world, context.allocator, 5)
	defer bh_world_destroy(&world)
	testing.expect_value(t, engine.object_pool_len(world.enemies), BH_INITIAL_ENEMIES)

	// When one frame runs at the 60 fps step
	start := time.tick_now()
	bh_world_update(&world, 1.0 / 60.0)
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	update_ms := elapsed * 1000

	// Then the update stays inside the 16.67 ms frame budget. Draw is separate.
	fmt.printfln("bullet heaven 1000 enemies: %.4f ms", update_ms)
	testing.expectf(t, update_ms < 16.67, "bullet heaven update: %.4f ms", update_ms)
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
auto_chess_battle_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given three units per side on the starting board
	rules: Auto_Chess_Rules
	ac_rules_init(&rules, 99)
	for shop_index in 0 ..< 3 {
		testing.expect(t, ac_rules_buy(&rules, shop_index), "buy must succeed")
	}
	for col in 4 ..= 6 {
		rules.selected_bench = 0
		testing.expect_value(t, ac_rules_place(&rules, 4, col), AC_Place_Error.Ok)
	}

	// When one battle resolves
	ac_rules_start_battle(&rules)
	start := time.tick_now()
	ac_rules_resolve(&rules)
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	battle_ms := elapsed * 1000

	// Then it stays under the 16 ms battle budget
	fmt.printfln("auto chess battle: %.4f ms", battle_ms)
	testing.expectf(t, battle_ms < 16.0, "auto chess battle: %.4f ms", battle_ms)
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
factory_belts_deliver_items_to_chest :: proc(t: ^testing.T) {
	// Given a miner, a belt line, and a chest
	grid: Factory_Grid
	factory_grid_init(&grid)
	factory_grid_set(&grid, 8, 2, .Miner, .East)
	for col in 3 ..= 12 {
		factory_grid_set(&grid, 8, col, .Belt, .East)
	}
	factory_grid_set(&grid, 8, 13, .Chest, .North)

	// When the grid runs for enough ticks
	for _ in 0 ..< 80 {
		factory_grid_tick(&grid)
	}

	// Then the chest holds at least one item
	testing.expectf(
		t,
		factory_grid_chest_total(&grid) > 0,
		"chest total: %d",
		factory_grid_chest_total(&grid),
	)
}

@(test)
factory_same_ticks_give_same_grid :: proc(t: ^testing.T) {
	// Given two identical demo grids
	first: Factory_Grid
	second: Factory_Grid
	factory_grid_init_demo(&first)
	factory_grid_init_demo(&second)

	// When both run the same number of fixed ticks
	for _ in 0 ..< 500 {
		factory_grid_tick(&first)
		factory_grid_tick(&second)
	}

	// Then every cell matches and the line has produced plates
	testing.expectf(t, factory_grid_chest_total(&first) > 0, "the demo line must deliver plates")
	for row in 0 ..< FACTORY_SIZE {
		for col in 0 ..< FACTORY_SIZE {
			testing.expectf(
				t,
				first.cells[row][col] == second.cells[row][col],
				"cell %d,%d differs",
				row,
				col,
			)
		}
	}
}

@(test)
factory_save_round_trip_restores_grid :: proc(t: ^testing.T) {
	// Given a grid with items and machine counters
	grid: Factory_Grid
	factory_grid_init_demo(&grid)
	for _ in 0 ..< 120 {
		factory_grid_tick(&grid)
	}
	grid.cells[0][0] = {
		building    = .Chest,
		ore_count   = 3,
		plate_count = 2,
	}

	// When the grid is encoded and decoded
	bytes, encode_error := engine.save_encode(grid, FACTORY_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the grid must encode")
	defer delete(bytes)

	loaded: Factory_Grid
	version, decode_error := engine.save_decode(bytes, &loaded, FACTORY_SAVE_VERSION)

	// Then the version and every cell are restored
	testing.expect(t, engine.save_error_ok(decode_error), "the grid must decode")
	testing.expect_value(t, version, u32(FACTORY_SAVE_VERSION))
	testing.expect_value(t, loaded, grid)
}

@(test)
factory_tick_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a demo grid
	grid: Factory_Grid
	factory_grid_init_demo(&grid)
	ticks := 10000

	// When 10,000 fixed ticks run
	start := time.tick_now()
	for _ in 0 ..< ticks {
		factory_grid_tick(&grid)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(ticks)

	// Then the average tick stays under the 2 ms factory budget
	fmt.printfln("factory tick: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 2.0, "factory tick: %.4f ms", average_ms)
}

@(test)
rts_path_goes_around_the_wall :: proc(t: ^testing.T) {
	// Given a wall between the start and the goal
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)

	// When a path is searched across the wall
	start := engine.Tile_Position{10, 15}
	goal := engine.Tile_Position{30, 15}
	path, found := rts_world_path_to_tile(&world, start, goal)
	defer delete(path)

	// Then every step is walkable and the path uses a gap in the wall
	testing.expect(t, found, "a path must exist")
	testing.expectf(t, len(path) > 20, "path length: %d", len(path))
	used_gap := false
	for tile in path {
		testing.expectf(
			t,
			rts_tile_walkable(&world.tile_map, tile),
			"path tile %v must be walkable",
			tile,
		)
		if tile.x == RTS_WALL_COLUMN &&
		   (tile.y < RTS_WAVE_GAP_ROW || tile.y >= RTS_MAP_HEIGHT - RTS_WAVE_GAP_ROW) {
			used_gap = true
		}
	}
	testing.expect(t, used_gap, "the path must pass through a wall gap")
}

@(test)
rts_commands_assign_paths_and_targets :: proc(t: ^testing.T) {
	// Given all player units selected
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)

	selected := rts_world_select_box(
		&world,
		{2 * RTS_TILE_SIZE, 5 * RTS_TILE_SIZE},
		{8 * RTS_TILE_SIZE, 17 * RTS_TILE_SIZE},
	)
	testing.expect_value(t, selected, RTS_UNITS_PER_SIDE)

	// When the group receives a move command
	assigned := rts_world_command_move(&world, {900, 480})
	testing.expect_value(t, assigned, selected)
	for unit in world.units[:world.unit_count] {
		if unit.team != .Player || !unit.selected {
			continue
		}
		testing.expect_value(t, unit.order, Rts_Order.Move)
		testing.expectf(t, unit.path_len > 0, "a move command must set a path")
	}

	// When the group receives an attack command
	enemy_index := -1
	for index in 0 ..< world.unit_count {
		if world.units[index].team == .Enemy {
			enemy_index = index
			break
		}
	}
	testing.expect(t, enemy_index >= 0, "the enemy group must exist")
	assigned = rts_world_command_attack(&world, enemy_index)
	testing.expect_value(t, assigned, selected)
	for unit in world.units[:world.unit_count] {
		if unit.team != .Player || !unit.selected {
			continue
		}
		testing.expect_value(t, unit.order, Rts_Order.Attack)
		testing.expect_value(t, unit.attack_target, enemy_index)
	}
}

@(test)
rts_units_auto_acquire_and_attack :: proc(t: ^testing.T) {
	// Given one player and one enemy unit within the aggro radius
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)

	enemy_index := -1
	for index in 0 ..< world.unit_count {
		if world.units[index].team == .Enemy {
			enemy_index = index
			break
		}
	}
	testing.expect(t, enemy_index >= 0, "the enemy group must exist")
	world.units[0].position = {500, 500}
	world.units[enemy_index].position = {600, 500}

	// When the two units run for two simulated seconds
	for _ in 0 ..< 120 {
		rts_world_step(&world, 1.0 / 60.0)
	}

	// Then the player unit closes in and damages the enemy
	testing.expectf(
		t,
		world.units[enemy_index].hp < world.units[enemy_index].max_hp,
		"enemy hp after combat: %d",
		world.units[enemy_index].hp,
	)
}

@(test)
rts_units_do_not_stack_after_group_move :: proc(t: ^testing.T) {
	// Given every player unit ordered to one spot
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	_ = rts_world_select_box(&world, {0, 0}, {f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)})
	_ = rts_world_command_move(&world, {400, 480})

	// When the group moves for ten simulated seconds
	for _ in 0 ..< 600 {
		rts_world_step(&world, 1.0 / 60.0)
	}

	// Then no two living units share a stack
	minimum := f32(RTS_UNIT_SEPARATION - 1)
	for index_a in 0 ..< world.unit_count {
		a := world.units[index_a]
		if a.hp <= 0 {
			continue
		}
		for index_b in index_a + 1 ..< world.unit_count {
			b := world.units[index_b]
			if b.hp <= 0 {
				continue
			}
			distance := engine.vec_distance(a.position, b.position)
			testing.expectf(
				t,
				distance >= minimum,
				"units %d and %d stack at %.1f px",
				index_a,
				index_b,
				distance,
			)
		}
	}
}

@(test)
rts_units_follow_parallel_lanes :: proc(t: ^testing.T) {
	// Given two units on the same path with different lane offsets
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)

	start := engine.Tile_Position{3, 3}
	goal := engine.Tile_Position{10, 3}
	path, found := rts_world_path_to_tile(&world, start, goal)
	testing.expect(t, found, "the lane test needs a path")
	defer delete(path)

	first := &world.units[0]
	second := &world.units[1]
	first.position = rts_world_tile_center(&world, start)
	second.position = first.position
	first.lane_offset = -12
	second.lane_offset = 12
	for unit in ([2]^Rts_Unit{first, second}) {
		unit.path_len = len(path)
		for index in 0 ..< len(path) {
			unit.path[index] = path[index]
		}
		unit.path_index = 1
	}

	// When both follow the same path for half a second
	for _ in 0 ..< 30 {
		_ = rts_world_follow_path(&world, first, 1.0 / 60.0)
		_ = rts_world_follow_path(&world, second, 1.0 / 60.0)
	}

	// Then they travel in different lanes
	testing.expectf(
		t,
		abs(first.position.y - second.position.y) > 10,
		"lane separation: %.1f px",
		abs(first.position.y - second.position.y),
	)
}

@(test)
rts_minimap_shows_units_and_camera :: proc(t: ^testing.T) {
	// Given a world and a minimap pixel buffer
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	minimap := engine.Minimap {
		width  = RTS_MAP_WIDTH,
		height = RTS_MAP_HEIGHT,
		pixels = make([]engine.Color, RTS_MAP_WIDTH * RTS_MAP_HEIGHT),
	}
	defer delete(minimap.pixels)

	// When the minimap is filled with a camera view
	rts_world_fill_minimap(&world, &minimap, {0, 0, 640, 480})

	// Then both teams and the camera rectangle have pixels
	player_seen := false
	enemy_seen := false
	camera_seen := false
	for pixel in minimap.pixels {
		if pixel == RTS_MINIMAP_PLAYER_COLOR {
			player_seen = true
		}
		if pixel == RTS_MINIMAP_ENEMY_COLOR {
			enemy_seen = true
		}
		if pixel == RTS_MINIMAP_CAMERA_COLOR {
			camera_seen = true
		}
	}
	testing.expect(t, player_seen, "the minimap must show player units")
	testing.expect(t, enemy_seen, "the minimap must show enemy units")
	testing.expect(t, camera_seen, "the minimap must show the camera rectangle")

	unit := world.units[0]
	tile := rts_world_tile_at(&world, unit.position)
	pixel, inside := engine.minimap_tile_to_texture(minimap, tile)
	testing.expect(t, inside, "the unit tile must be on the minimap")
	testing.expect_value(
		t,
		minimap.pixels[pixel.y * minimap.width + pixel.x],
		RTS_MINIMAP_PLAYER_COLOR,
	)
}

@(test)
rts_forty_units_update_under_budget :: proc(t: ^testing.T) {
	// Given both groups with orders across the wall
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	_ = rts_world_select_box(&world, {0, 0}, {f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)})
	command_start := time.tick_now()
	_ = rts_world_command_move(&world, {900, 480})
	_ = rts_world_send_wave(&world)
	command_ms := time.duration_seconds(time.tick_diff(command_start, time.tick_now())) * 1000
	steps := 120

	// When 40 units update for two simulated seconds
	start := time.tick_now()
	for _ in 0 ..< steps {
		rts_world_step(&world, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(steps)

	// Then the group command and the average update stay under the 4 ms RTS budget
	fmt.printfln("rts command: %.4f ms; rts update: %.4f ms", command_ms, average_ms)
	testing.expectf(t, command_ms < 4.0, "rts command: %.4f ms", command_ms)
	testing.expectf(t, average_ms < 4.0, "rts update: %.4f ms", average_ms)
}

@(test)
colony_runs_one_day_without_starvation :: proc(t: ^testing.T) {
	// Given a fresh colony
	world: Colony_World
	colony_world_init(&world)

	// When one full day runs at the fixed step
	frame := 0
	for world.day < 2 && frame < (COLONY_DAY_SECONDS + 5) * 60 {
		colony_world_step(&world, 1.0 / 60.0)
		frame += 1
	}

	// Then every colonist lives, nobody starves, and every job has finished
	testing.expectf(t, world.elapsed >= COLONY_DAY_SECONDS, "day time: %.1f", world.elapsed)
	testing.expectf(t, world.day >= 2, "day count: %d", world.day)
	testing.expect_value(t, colony_alive_count(&world), COLONY_COLONIST_COUNT)
	testing.expect_value(t, world.starving, 0)
	testing.expectf(t, world.completed_haul > 0, "haul jobs: %d", world.completed_haul)
	testing.expectf(t, world.completed_build > 0, "build jobs: %d", world.completed_build)
	testing.expectf(t, world.completed_farm > 0, "farm jobs: %d", world.completed_farm)
	testing.expectf(t, world.completed_rest > 0, "rest jobs: %d", world.completed_rest)
	testing.expectf(t, world.build_complete, "the hut must be finished")
}

@(test)
colony_needs_fall_and_rise_with_the_day :: proc(t: ^testing.T) {
	// Given a fresh colony at the start of the day
	world: Colony_World
	colony_world_init(&world)
	start_rest := colony_average_need(&world, .Rest)

	// When the day runs to the middle of the work period
	for _ in 0 ..< 30 * 60 {
		colony_world_step(&world, 1.0 / 60.0)
	}
	middle_rest := colony_average_need(&world, .Rest)

	// Then rest has fallen, and night work raises it again
	testing.expectf(
		t,
		middle_rest < start_rest,
		"rest fell: %.2f -> %.2f",
		start_rest,
		middle_rest,
	)
	for _ in 0 ..< 25 * 60 {
		colony_world_step(&world, 1.0 / 60.0)
	}
	night_rest := colony_average_need(&world, .Rest)
	testing.expectf(
		t,
		night_rest > middle_rest,
		"rest rose at night: %.2f -> %.2f",
		middle_rest,
		night_rest,
	)
}

@(test)
colony_colonists_do_not_stack :: proc(t: ^testing.T) {
	// Given a fresh colony
	world: Colony_World
	colony_world_init(&world)

	// When the colony works through the busy part of the day
	for _ in 0 ..< 30 * 60 {
		colony_world_step(&world, 1.0 / 60.0)
	}

	// Then no two living colonists share a spot
	minimum := f32(COLONY_SEPARATION - 2)
	for index_a in 0 ..< COLONY_COLONIST_COUNT {
		a := world.colonists[index_a]
		if !a.alive {
			continue
		}
		for index_b in index_a + 1 ..< COLONY_COLONIST_COUNT {
			b := world.colonists[index_b]
			if !b.alive {
				continue
			}
			distance := engine.vec_distance(a.position, b.position)
			testing.expectf(
				t,
				distance >= minimum,
				"%s and %s stack at %.1f px",
				colony_colonist_name(a.name),
				colony_colonist_name(b.name),
				distance,
			)
		}
	}
}

@(test)
colony_save_round_trip_restores_state :: proc(t: ^testing.T) {
	// Given a colony with jobs, needs, stores, and a finished hut
	world: Colony_World
	colony_world_init(&world)
	for _ in 0 ..< 40 * 60 {
		colony_world_step(&world, 1.0 / 60.0)
	}

	// When the world is encoded and decoded
	bytes, encode_error := engine.save_encode(world, COLONY_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the colony must encode")
	defer delete(bytes)

	loaded: Colony_World
	version, decode_error := engine.save_decode(bytes, &loaded, COLONY_SAVE_VERSION)

	// Then the map, stores, jobs, and needs are restored
	testing.expect(t, engine.save_error_ok(decode_error), "the colony must decode")
	testing.expect_value(t, version, u32(COLONY_SAVE_VERSION))
	testing.expect_value(t, loaded.tiles, world.tiles)
	testing.expect_value(t, loaded.day, world.day)
	testing.expect_value(t, loaded.food, world.food)
	testing.expect_value(t, loaded.wood, world.wood)
	testing.expect_value(t, loaded.build_progress, world.build_progress)
	testing.expect_value(t, loaded.build_complete, world.build_complete)
	testing.expect_value(t, loaded.completed_haul, world.completed_haul)
	testing.expect_value(t, loaded.completed_build, world.completed_build)
	testing.expect_value(t, loaded.completed_farm, world.completed_farm)
	testing.expect_value(t, loaded.completed_rest, world.completed_rest)
	for index in 0 ..< COLONY_COLONIST_COUNT {
		testing.expect_value(t, loaded.colonists[index].name, world.colonists[index].name)
		testing.expect_value(t, loaded.colonists[index].job, world.colonists[index].job)
		testing.expect_value(t, loaded.colonists[index].target, world.colonists[index].target)
		testing.expect_value(t, loaded.colonists[index].alive, world.colonists[index].alive)
		testing.expectf(
			t,
			abs(loaded.colonists[index].food - world.colonists[index].food) < 0.001,
			"colonist %d food",
			index,
		)
		testing.expectf(
			t,
			abs(loaded.colonists[index].rest - world.colonists[index].rest) < 0.001,
			"colonist %d rest",
			index,
		)
		testing.expectf(
			t,
			abs(loaded.colonists[index].mood - world.colonists[index].mood) < 0.001,
			"colonist %d mood",
			index,
		)
	}
}

@(test)
colony_step_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a fresh colony
	world: Colony_World
	colony_world_init(&world)
	steps := 10000

	// When 10,000 fixed steps run
	start := time.tick_now()
	for _ in 0 ..< steps {
		colony_world_step(&world, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(steps)

	// Then the average step stays under the 2 ms colony budget
	fmt.printfln("colony step: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 2.0, "colony step: %.4f ms", average_ms)
}

@(test)
four_x_ten_turns_run_without_errors :: proc(t: ^testing.T) {
	// Given two identical worlds
	first: Four_X_World
	second: Four_X_World
	four_x_world_init(&first)
	four_x_world_init(&second)

	// When both play ten turns
	for _ in 0 ..< 10 {
		four_x_end_turn(&first)
		four_x_end_turn(&second)
	}

	// Then the turn advanced, the result is deterministic, and the state is valid
	testing.expect_value(t, first.turn, 11)
	testing.expect_value(t, first, second)
	testing.expect_value(t, first.city_count, 3)
	testing.expectf(t, four_x_explored_count(&first) > 0, "the player must have seen tiles")
	testing.expectf(
		t,
		four_x_city_count(&first, .Player) + four_x_city_count(&first, .AI) == 3,
		"all cities must have an owner",
	)
	for index in 0 ..< first.city_count {
		city := first.cities[index]
		testing.expectf(t, city.population >= 1, "city %d population", index)
		testing.expectf(t, city.hp > 0, "city %d hp", index)
	}
	for index in 0 ..< first.unit_count {
		unit := first.units[index]
		if unit.hp <= 0 {
			continue
		}
		testing.expectf(t, four_x_tile_in_bounds(unit.position), "unit %d position", index)
		testing.expectf(
			t,
			four_x_terrain_passable(&first, unit.position),
			"unit %d stands on water",
			index,
		)
	}
}

@(test)
four_x_turn_resolves_movement_combat_and_growth :: proc(t: ^testing.T) {
	// Given a player warrior, an adjacent enemy warrior, and a city
	world: Four_X_World
	four_x_world_init(&world)
	player := &world.units[0]
	enemy := &world.units[2]
	player.position = {5, 5}
	player.moves = 2
	enemy.position = {7, 5}
	initial_population := world.cities[0].population

	// When the player moves one tile and attacks
	testing.expect(t, four_x_player_move(&world, 0, {6, 5}), "the move must succeed")
	testing.expect_value(t, player.position, engine.Tile_Position{6, 5})
	testing.expect_value(t, player.moves, 1)
	enemy.position = {7, 5}
	testing.expect(t, four_x_attack_unit(&world, 0, 2), "the attack must succeed")
	testing.expect_value(t, enemy.hp, enemy.max_hp - four_x_unit_damage(.Warrior, .Player))

	// When a turn ends twice
	four_x_end_turn(&world)
	four_x_end_turn(&world)

	// Then the city has grown
	testing.expectf(
		t,
		world.cities[0].population > initial_population,
		"city growth: %d -> %d",
		initial_population,
		world.cities[0].population,
	)
}

@(test)
four_x_player_attacks_from_range :: proc(t: ^testing.T) {
	// Given a player warrior two tiles from an enemy warrior
	world: Four_X_World
	four_x_world_init(&world)
	player := &world.units[0]
	enemy := &world.units[2]
	player.position = {5, 5}
	player.moves = 2
	enemy.position = {7, 5}

	// When the player orders an attack
	testing.expect(t, four_x_player_attack_unit(&world, 0, 2), "the attack must reach")

	// Then the unit walked next to the target before it attacked
	testing.expect_value(t, player.position, engine.Tile_Position{6, 5})
	testing.expect_value(t, player.moves, 1)
	testing.expect_value(t, enemy.hp, enemy.max_hp - four_x_unit_damage(.Warrior, .Player))
	testing.expect(t, player.attacked, "the attack is spent")

	// When the player attacks an enemy city two tiles away
	four_x_world_init(&world)
	player = &world.units[0]
	player.position = {14, 10}
	player.moves = 4
	testing.expect(t, four_x_player_attack_city(&world, 0, 2), "the city attack must reach")
	testing.expect_value(t, player.position, engine.Tile_Position{15, 10})
	testing.expect_value(
		t,
		world.cities[2].hp,
		world.cities[2].max_hp - four_x_unit_damage(.Warrior, .Player),
	)
}

@(test)
four_x_player_units_are_stronger :: proc(t: ^testing.T) {
	// Given a fresh world with one unit of each kind on each team
	world: Four_X_World
	four_x_world_init(&world)
	player_warrior := world.units[0]
	player_scout := world.units[1]
	ai_warrior := world.units[2]
	ai_scout := world.units[3]

	// Then player units have more hp, damage, and scouting reach
	testing.expect(t, player_warrior.max_hp > ai_warrior.max_hp, "warrior hp")
	testing.expect(t, player_scout.max_hp > ai_scout.max_hp, "scout hp")
	testing.expect(
		t,
		four_x_unit_damage(.Warrior, .Player) > four_x_unit_damage(.Warrior, .AI),
		"warrior damage",
	)
	testing.expect(
		t,
		four_x_unit_damage(.Scout, .Player) > four_x_unit_damage(.Scout, .AI),
		"scout damage",
	)
	testing.expect(t, player_scout.max_moves > ai_scout.max_moves, "scout moves")
}

@(test)
four_x_fog_follows_units_and_cities :: proc(t: ^testing.T) {
	// Given a fresh world with fog from the starting units and cities
	world: Four_X_World
	four_x_world_init(&world)
	initial_explored := four_x_explored_count(&world)
	constant_tile := engine.Tile_Position{18, 18}
	testing.expect(t, !world.explored[constant_tile.y][constant_tile.x])

	// When the scout moves to the far corner and fog updates
	world.units[1].position = constant_tile
	four_x_update_fog(&world)

	// Then the new area is visible and explored
	testing.expect(
		t,
		world.visible[constant_tile.y][constant_tile.x],
		"the scout must see its tile",
	)
	testing.expect(t, world.explored[constant_tile.y][constant_tile.x], "the tile stays explored")
	testing.expectf(
		t,
		four_x_explored_count(&world) > initial_explored,
		"explored tiles: %d -> %d",
		initial_explored,
		four_x_explored_count(&world),
	)
}

@(test)
four_x_save_round_trip_restores_turn_map_and_fog :: proc(t: ^testing.T) {
	// Given a world after five turns with explored fog
	world: Four_X_World
	four_x_world_init(&world)
	for _ in 0 ..< 5 {
		four_x_end_turn(&world)
	}

	// When the world is encoded and decoded
	bytes, encode_error := engine.save_encode(world, FOUR_X_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the world must encode")
	defer delete(bytes)

	loaded: Four_X_World
	version, decode_error := engine.save_decode(bytes, &loaded, FOUR_X_SAVE_VERSION)

	// Then the turn, map, cities, units, and fog are restored
	testing.expect(t, engine.save_error_ok(decode_error), "the world must decode")
	testing.expect_value(t, version, u32(FOUR_X_SAVE_VERSION))
	testing.expect_value(t, loaded.turn, world.turn)
	testing.expect_value(t, loaded.terrain, world.terrain)
	testing.expect_value(t, loaded.explored, world.explored)
	testing.expect_value(t, loaded.visible, world.visible)
	testing.expect_value(t, loaded.cities, world.cities)
	testing.expect_value(t, loaded.units, world.units)
	testing.expect_value(t, loaded.city_count, world.city_count)
	testing.expect_value(t, loaded.unit_count, world.unit_count)
}

@(test)
four_x_turn_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a fresh world
	world: Four_X_World
	four_x_world_init(&world)
	turns := 200

	// When 200 turns run
	start := time.tick_now()
	for _ in 0 ..< turns {
		four_x_end_turn(&world)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(turns)

	// Then the average turn stays under the 16 ms 4X budget
	fmt.printfln("four_x turn: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 16.0, "four_x turn: %.4f ms", average_ms)
}

@(test)
examples_wave_four_ids_use_the_planned_waves :: proc(t: ^testing.T) {
	// Given the five wave 4 example ids
	wave_four_a := [3]Example_Id{.Platformer, .Physics_Puzzle, .Tower_Defense}
	wave_four_b := [2]Example_Id{.Roguelike, .Stealth}

	// Then each id reports the wave from the plan
	for id in wave_four_a {
		testing.expect_value(t, example_wave(id), Example_Wave.Four_A)
	}
	for id in wave_four_b {
		testing.expect_value(t, example_wave(id), Example_Wave.Four_B)
	}
}

@(test)
examples_wave_five_has_the_skeleton_demo :: proc(t: ^testing.T) {
	// Given the skeleton demo id
	// Then it reports the new wave, so the wave 4 ids keep their values
	testing.expect_value(t, example_wave(.Skeleton_Demo), Example_Wave.Five)
	// And it reuses the launcher loop until its own track lands
	testing.expect_value(t, example_music_path(.Skeleton_Demo), EXAMPLE_LAUNCHER_MUSIC)
}

@(test)
examples_wave_four_scenes_register_full_callbacks :: proc(t: ^testing.T) {
	// Given each wave 4 id
	for id in ([5]Example_Id{.Platformer, .Physics_Puzzle, .Tower_Defense, .Roguelike, .Stealth}) {
		scene := example_scene_create(id)

		// Then the scene has every callback and its own data variant
		testing.expectf(t, scene.scene_init != nil, "%v scene_init", id)
		testing.expectf(t, scene.scene_update != nil, "%v scene_update", id)
		testing.expectf(t, scene.scene_fixed_update != nil, "%v scene_fixed_update", id)
		testing.expectf(t, scene.scene_draw != nil, "%v scene_draw", id)
		testing.expectf(t, scene.scene_destroy != nil, "%v scene_destroy", id)

		matches := false
		#partial switch &variant in scene.scene_data {
		case Platformer_Scene_Data:
			matches = id == .Platformer
		case Physics_Puzzle_Scene_Data:
			matches = id == .Physics_Puzzle
		case Tower_Defense_Scene_Data:
			matches = id == .Tower_Defense
		case Roguelike_Scene_Data:
			matches = id == .Roguelike
		case Stealth_Scene_Data:
			matches = id == .Stealth
		}
		testing.expectf(t, matches, "%v uses its own scene data", id)
	}
}

@(test)
examples_wave_four_scenes_use_the_launcher_music :: proc(t: ^testing.T) {
	// Given each wave 4 id
	for id in ([5]Example_Id{.Platformer, .Physics_Puzzle, .Tower_Defense, .Roguelike, .Stealth}) {
		// Then it falls back to the launcher loop until its own track lands
		testing.expect_value(t, example_music_path(id), EXAMPLE_LAUNCHER_MUSIC)
	}
}

@(test)
example_music_bytes_are_unique_per_scene :: proc(t: ^testing.T) {
	// Given the launcher, colony, and 4X tracks in the embedded pack
	launcher, launcher_found := example_asset_bytes(EXAMPLE_LAUNCHER_MUSIC)
	colony, colony_found := example_asset_bytes(EXAMPLE_COLONY_MUSIC)
	four_x, four_x_found := example_asset_bytes(EXAMPLE_FOUR_X_MUSIC)

	// Then each scene carries different music bytes
	testing.expect(t, launcher_found && colony_found && four_x_found)
	testing.expect(t, !slice.equal(launcher, colony), "colony music must differ from launcher")
	testing.expect(t, !slice.equal(launcher, four_x), "4X music must differ from launcher")
	testing.expect(t, !slice.equal(colony, four_x), "colony and 4X music must differ")
}

@(test)
example_asset_bytes_has_every_asset :: proc(t: ^testing.T) {
	paths := []string {
		EXAMPLE_SHARED_ATLAS_IMAGE,
		EXAMPLE_SHARED_ATLAS_DESCRIPTOR,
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
		EXAMPLE_BUNNYMARK_BUNNY,
		EXAMPLE_SKELETON_RIG,
	}

	for path in paths {
		bytes, found := example_asset_bytes(path)
		testing.expectf(t, found, "asset is embedded: %s", path)
		testing.expectf(t, len(bytes) > 0, "asset is not empty: %s", path)
	}
}

@(test)
example_shared_atlas_has_scene_tiles :: proc(t: ^testing.T) {
	// Given the embedded shared atlas descriptor
	descriptor_bytes, found := example_asset_bytes(EXAMPLE_SHARED_ATLAS_DESCRIPTOR)
	testing.expect(t, found, "the shared atlas descriptor is embedded")
	if !found {
		return
	}

	// When the engine parses it without an image, so no window or GPU is needed
	atlas: engine.Texture_Atlas
	parsed := engine.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		descriptor_bytes,
		context.allocator,
	)
	defer engine.texture_atlas_destroy(&atlas)
	if !testing.expect(t, parsed, "the shared atlas descriptor parses") {
		return
	}

	// Then it holds every tile the migrated scenes and the shell ask for
	required := []string{"badge", "player", "enemy", "shot", "gem", "particle", "tire"}
	for name in required {
		_, tile_found := engine.texture_atlas_get_tile(atlas, name)
		testing.expectf(t, tile_found, "shared atlas has the %q tile", name)
	}
}

@(test)
skeleton_demo_rig_loads_and_plays :: proc(t: ^testing.T) {
	// Given the compiled hero rig in the embedded pack
	bytes, found := example_asset_bytes(EXAMPLE_SKELETON_RIG)
	testing.expect(t, found, "the compiled rig is embedded")
	if !found {
		return
	}

	// When the rig loads with the tracking allocator and plays the wave clip
	skeleton, err := engine.skeleton_load_from_bytes(bytes)
	defer engine.skeleton_destroy(&skeleton)
	if !testing.expectf(
		t,
		err == .None,
		"rig load failed: %s",
		engine.skeleton_error_string(err),
	) {
		return
	}
	testing.expect(t, engine.skeleton_play(&skeleton, "wave"), "the wave clip exists")
	testing.expect(t, engine.skeleton_play(&skeleton, "idle"), "the idle clip exists")
	testing.expect(t, engine.skeleton_play(&skeleton, "walk"), "the walk clip exists")
	testing.expect(t, engine.skeleton_play(&skeleton, "slash"), "the slash clip exists")
	testing.expect(t, engine.skeleton_play(&skeleton, "wave"), "the wave clip plays again")

	// Then it has the demo bone and slot counts, and one update advances it
	testing.expect_value(t, engine.skeleton_bone_count(&skeleton), 11)
	testing.expect_value(t, engine.skeleton_slot_count(&skeleton), 11)
	engine.skeleton_update(&skeleton, 0.25)
	testing.expectf(
		t,
		engine.skeleton_time(&skeleton) >= 0.25,
		"time after one update: %.3f",
		engine.skeleton_time(&skeleton),
	)
}

@(test)
skeleton_demo_scene_init_loads_the_rig :: proc(t: ^testing.T) {
	// Given a fresh scene variant and shared game data
	scene_data: Example_Scene_Data = Skeleton_Demo_Scene_Data{}
	game_data: Example_Data

	// When the scene initializes
	skeleton_demo_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	defer engine.skeleton_destroy(&scene.skeleton)

	// Then the rig plays and one update advances its time
	testing.expect_value(t, engine.skeleton_slot_count(&scene.skeleton), 11)
	testing.expect_value(t, scene.current_clip, Skeleton_Demo_Clip.Idle)
	testing.expect(t, scene.upper_bone >= 0, "the sword arm bone is found")
	testing.expect(t, scene.lower_bone >= 0, "the forearm bone is found")
	testing.expect(t, engine.skeleton_is_playing(&scene.skeleton), "the idle clip must play")
	engine.skeleton_update(&scene.skeleton, 0.25)
	testing.expectf(
		t,
		engine.skeleton_time(&scene.skeleton) >= 0.25,
		"time after one update: %.3f",
		engine.skeleton_time(&scene.skeleton),
	)
}

@(test)
skeleton_demo_direction_prefers_one_axis :: proc(t: ^testing.T) {
	// Given the two held keys for each case
	// When the scene turns them into a movement axis
	// Then both keys or no keys stop the hero, and one key sets a side
	testing.expect_value(t, _skeleton_demo_scene_direction(false, false), f32(0))
	testing.expect_value(t, _skeleton_demo_scene_direction(true, true), f32(0))
	testing.expect_value(t, _skeleton_demo_scene_direction(true, false), f32(-1))
	testing.expect_value(t, _skeleton_demo_scene_direction(false, true), f32(1))
}

@(test)
skeleton_demo_move_stays_on_the_stage :: proc(t: ^testing.T) {
	// Given a hero one step from each stage edge
	near_right := engine.Vec2{SKELETON_DEMO_MAX_X - 1, 150}
	near_left := engine.Vec2{SKELETON_DEMO_MIN_X + 1, 150}

	// When the hero walks one full second past the edge
	right := _skeleton_demo_scene_move(near_right, 1, 1)
	left := _skeleton_demo_scene_move(near_left, -1, 1)

	// Then the position clamps to the stage and keeps its y
	testing.expect_value(t, right.x, SKELETON_DEMO_MAX_X)
	testing.expect_value(t, right.y, f32(150))
	testing.expect_value(t, left.x, SKELETON_DEMO_MIN_X)
	testing.expect_value(t, left.y, f32(150))
}

@(test)
skeleton_demo_aim_target_pulls_back_by_the_blade :: proc(t: ^testing.T) {
	// Given a shoulder and a mouse 100 pixels to its right
	shoulder := engine.Vec2{0, 0}
	mouse := engine.Vec2{100, 0}

	// When the aim target is built
	target := _skeleton_demo_scene_aim_target(shoulder, mouse)

	// Then the wrist stops one blade length short of the cursor
	testing.expect_value(t, target.x, f32(100) - SKELETON_DEMO_SWORD_REACH)
	testing.expect_value(t, target.y, f32(0))

	// Given a mouse inside the blade reach
	// Then the wrist target stays on the cursor
	close_target := _skeleton_demo_scene_aim_target(shoulder, {10, 0})
	testing.expect_value(t, close_target, engine.Vec2{10, 0})
}

@(test)
skeleton_demo_bone_index_finds_the_sword_arm :: proc(t: ^testing.T) {
	// Given a scene with the rig
	scene_data: Example_Scene_Data = Skeleton_Demo_Scene_Data{}
	game_data: Example_Data
	skeleton_demo_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	defer engine.skeleton_destroy(&scene.skeleton)

	// When the sword arm bones are looked up by name
	upper := _skeleton_demo_scene_bone_index(&scene.skeleton, "arm_upper")
	lower := _skeleton_demo_scene_bone_index(&scene.skeleton, "arm_lower")

	// Then the scene stored the same indices, and a missing name returns -1
	testing.expect_value(t, scene.upper_bone, upper)
	testing.expect_value(t, scene.lower_bone, lower)
	testing.expect(t, upper >= 0 && lower >= 0, "the sword arm bones exist")
	testing.expect_value(t, _skeleton_demo_scene_bone_index(&scene.skeleton, "missing"), -1)
}

@(test)
skeleton_demo_slash_returns_to_the_walk_clip :: proc(t: ^testing.T) {
	// Given a scene with the rig and a slash in progress
	scene_data: Example_Scene_Data = Skeleton_Demo_Scene_Data{}
	game_data: Example_Data
	skeleton_demo_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Skeleton_Demo_Scene_Data)
	defer engine.skeleton_destroy(&scene.skeleton)
	_skeleton_demo_scene_slash(scene, &game_data)

	// When the slash timer runs out while the walk key is held
	scene.slash_timer = 0
	_skeleton_demo_scene_resume(scene, 1)

	// Then the walk clip plays
	testing.expect_value(t, scene.current_clip, Skeleton_Demo_Clip.Walk)
}

@(test)
example_shell_handle_back_closes_settings_and_pauses_cleanly :: proc(t: ^testing.T) {
	data := new(Example_Data)
	defer free(data)
	state := new(engine.Engine_State)
	defer free(state)
	defer {
		example_shell_rebind_action = nil
		example_shell_message = ""
		_example_shell_pause_root = nil
	}

	// Given the settings panel is open with a waiting rebind
	data.show_settings = true
	example_shell_rebind_action = .Pause
	example_shell_message = "Listening"
	state.ui.ctx.nav_back_pressed = true

	// When UI back runs
	example_shell_handle_back(data, state)

	// Then settings close and the rebind and message clear
	testing.expect_value(t, data.show_settings, false)
	testing.expect(t, example_shell_rebind_action == nil, "expected rebind cancelled")
	testing.expect_value(t, example_shell_message, "")

	// Given the pause panel owns focused navigation
	pause_root: engine.UI_Container
	_example_shell_pause_root = &pause_root
	data.paused = true
	state.ui.ctx.nav_back_pressed = true
	state.ui.ctx.nav_active = true
	state.ui.ctx.nav_id = 42
	state.ui.ctx.nav_item_count = 1
	state.ui.ctx.nav_items[0] = engine.UI_Nav_Item {
		id   = 42,
		root = &pause_root,
	}

	// When UI back runs
	example_shell_handle_back(data, state)

	// Then the game resumes
	testing.expect_value(t, data.paused, false)

	// Given the pause panel owns only a remembered hidden focus
	data.paused = true
	state.ui.ctx.nav_back_pressed = true
	state.ui.ctx.nav_active = false
	state.ui.ctx.nav_id = 42
	state.ui.ctx.nav_items[0] = engine.UI_Nav_Item {
		id   = 42,
		root = &pause_root,
	}

	// When UI back runs
	example_shell_handle_back(data, state)

	// Then the game resumes even though mouse movement hid the focus ring
	testing.expect_value(t, data.paused, false)

	// Given a scene result menu owns focused navigation
	scene_root: engine.UI_Container
	data.paused = true
	state.ui.ctx.nav_back_pressed = true
	state.ui.ctx.nav_items[0] = engine.UI_Nav_Item {
		id   = 43,
		root = &scene_root,
	}
	state.ui.ctx.nav_id = 43

	// When UI back runs
	example_shell_handle_back(data, state)

	// Then the shell pause state stays alone
	testing.expect_value(t, data.paused, true)

	// Given a scene modal is active
	state.ui.ctx.modal_active = true
	state.ui.ctx.nav_back_pressed = true

	// When UI back runs
	example_shell_handle_back(data, state)

	// Then the shell pause state still stays alone
	testing.expect_value(t, data.paused, true)
}

@(test)
example_shell_pause_action_works_without_consumed_keyboard :: proc(t: ^testing.T) {
	data := new(Example_Data)
	defer free(data)
	engine.input_map_init(&data.action_map)
	defer engine.input_map_destroy(&data.action_map)
	example_action_bind_defaults(&data.action_map)
	data.scene_manager.current_scene_id = .Bullet_Heaven
	state := new(engine.Engine_State)
	defer free(state)
	defer {
		example_shell_rebind_action = nil
		example_shell_message = ""
	}

	// When an unconsumed P press arrives
	engine.input_script_apply(&state.input_manager, {}, pressed = {.P})
	example_shell_update_input(data, state)
	// Then the shell pauses
	testing.expect_value(t, data.paused, true)

	// When another unconsumed P press arrives
	engine.input_script_apply(&state.input_manager, {}, pressed = {.P})
	example_shell_update_input(data, state)
	// Then the shell resumes
	testing.expect_value(t, data.paused, false)
}

@(test)
example_shell_pause_action_is_suppressed_over_modal_and_result_menu :: proc(t: ^testing.T) {
	data := new(Example_Data)
	defer free(data)
	engine.input_map_init(&data.action_map)
	defer engine.input_map_destroy(&data.action_map)
	example_action_bind_defaults(&data.action_map)
	data.scene_manager.current_scene_id = .Bullet_Heaven
	state := new(engine.Engine_State)
	defer free(state)
	defer {
		example_shell_rebind_action = nil
		example_shell_message = ""
		_example_shell_pause_root = nil
	}

	// Given a scene modal is active
	state.ui.ctx.modal_active = true

	// When an unconsumed P press arrives
	engine.input_script_apply(&state.input_manager, {}, pressed = {.P})
	example_shell_update_input(data, state)

	// Then the shell does not pause over the modal
	testing.expect_value(t, data.paused, false)

	// When the modal closes and another P press arrives
	state.ui.ctx.modal_active = false
	engine.input_script_apply(&state.input_manager, {}, pressed = {.P})
	example_shell_update_input(data, state)

	// Then the shell pauses as usual
	testing.expect_value(t, data.paused, true)

	// Given a custom scene result menu owns focused navigation
	scene_root: engine.UI_Container
	data.paused = false
	state.ui.ctx.nav_active = true
	state.ui.ctx.nav_id = 91
	state.ui.ctx.nav_item_count = 1
	state.ui.ctx.nav_items[0] = engine.UI_Nav_Item {
		id   = 91,
		root = &scene_root,
	}

	// When an unconsumed P press arrives
	engine.input_script_apply(&state.input_manager, {}, pressed = {.P})
	example_shell_update_input(data, state)

	// Then the shell does not pause over the result menu
	testing.expect_value(t, data.paused, false)
}
