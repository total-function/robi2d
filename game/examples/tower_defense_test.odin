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

@(private)
td_test_set_axis :: proc(
	test_input: ^_Example_Gamepad_Test_Input,
	axis: engine.Gamepad_Axis,
	value: f32,
) {
	test_input.state.axes[axis] = value
	_example_gamepad_test_current = test_input.state
}

@(test)
tower_defense_camera_pan_reads_left_stick_and_keyboard :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a camera at the board center and a left stick pushed right
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	td_test_set_axis(&test_input, .Left_Stick_X, 1)
	state := new(engine.Engine_State)
	defer free(state)
	state.input_manager.scripted_input_active = true
	state.camera.target = {f32(TD_WORLD_SIZE) / 2, f32(TD_WORLD_SIZE) / 2}
	state.time.delta = 1.0 / 60.0
	start := state.camera.target

	// When the camera pans
	td_scene_pan_camera(state)

	// Then the left stick moves the camera at the keyboard pan speed
	expected := start.x + TD_CAMERA_PAN_SPEED * state.time.delta
	testing.expectf(t, abs(state.camera.target.x - expected) < 0.01, "x: %v", state.camera.target)
	testing.expectf(t, abs(state.camera.target.y - start.y) < 0.01, "y: %v", state.camera.target)

	// When the gamepad is idle and the W key is held
	_example_gamepad_test_setup(&test_input)
	state.camera.target = start
	engine.input_script_apply(&state.input_manager, {.W})
	td_scene_pan_camera(state)

	// Then the keyboard still pans the camera
	testing.expectf(
		t,
		abs(state.camera.target.y - (start.y - TD_CAMERA_PAN_SPEED * state.time.delta)) < 0.01,
		"y: %v",
		state.camera.target,
	)
}

@(test)
tower_defense_camera_zoom_uses_triggers_and_clamps :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene zoom and no trigger input
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	scene: Tower_Defense_Scene_Data
	scene.camera_zoom = 0.8

	// When the zoom updates with no trigger
	zoom := td_scene_apply_gamepad_zoom(&scene, &test_input.input, 1.0 / 60.0)
	// Then the zoom stays at the fit value
	testing.expectf(t, abs(zoom - 0.8) < 0.001, "zoom: %v", zoom)

	// When the right trigger is held
	td_test_set_axis(&test_input, .Right_Trigger, 1)
	zoom = td_scene_apply_gamepad_zoom(&scene, &test_input.input, 1.0 / 60.0)
	// Then the zoom rises by the trigger step
	expected := f32(0.8 + TD_ZOOM_SPEED / 60.0)
	testing.expectf(t, abs(zoom - expected) < 0.001, "zoom: %v", zoom)

	// When a long right trigger press needs clamping
	zoom = td_scene_apply_gamepad_zoom(&scene, &test_input.input, 100)
	// Then the zoom stops at the upper limit
	testing.expect_value(t, zoom, f32(TD_ZOOM_MAX))

	// When the left trigger is held for a long time
	td_test_set_axis(&test_input, .Right_Trigger, 0)
	td_test_set_axis(&test_input, .Left_Trigger, 1)
	zoom = td_scene_apply_gamepad_zoom(&scene, &test_input.input, 100)
	// Then the zoom stops at the lower limit
	testing.expect_value(t, zoom, f32(TD_ZOOM_MIN))
}

@(test)
tower_defense_gamepad_cursor_moves_and_clamps :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a cursor at the board center and the D-pad held right
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Right},
	)
	scene: Tower_Defense_Scene_Data
	scene.cursor = {10, 10}

	// When the cursor updates once
	td_scene_update_gamepad_cursor(&scene, &test_input.input, 1.0 / 60.0)

	// Then it moves one tile right and marks the cursor active
	testing.expect_value(t, scene.cursor, engine.Tile_Position{11, 10})
	testing.expect(t, scene.gamepad_cursor_active, "the gamepad cursor must activate")

	// When the direction is still held before the repeat delay
	td_scene_update_gamepad_cursor(&scene, &test_input.input, 0.1)
	// Then the cursor stays on the same tile
	testing.expect_value(t, scene.cursor, engine.Tile_Position{11, 10})

	// When the repeat delay passes
	td_scene_update_gamepad_cursor(&scene, &test_input.input, EXAMPLE_GAMEPAD_REPEAT_DELAY)
	// Then the cursor moves one more tile
	testing.expect_value(t, scene.cursor, engine.Tile_Position{12, 10})

	// Given a cursor on the right edge
	scene.cursor = {TD_GRID_SIZE - 1, 0}
	scene.gamepad_nav = {}
	_example_gamepad_test_setup(
		&test_input,
		buttons_held = {engine.Gamepad_Button.Left_Face_Right},
	)
	// When the cursor tries to move past the edge
	td_scene_update_gamepad_cursor(&scene, &test_input.input, 1.0 / 60.0)
	// Then it clamps to the last column
	testing.expect_value(t, scene.cursor, engine.Tile_Position{TD_GRID_SIZE - 1, 0})

	// Given a cursor on the bottom edge
	scene.cursor = {0, TD_GRID_SIZE - 1}
	scene.gamepad_nav = {}
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Down})
	// When the cursor tries to move past the bottom edge
	td_scene_update_gamepad_cursor(&scene, &test_input.input, 1.0 / 60.0)
	// Then it clamps to the last row
	testing.expect_value(t, scene.cursor, engine.Tile_Position{0, TD_GRID_SIZE - 1})
}

@(test)
tower_defense_gamepad_build_erase_cycle_and_wave_buttons :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene with gold and the cursor on an open tile
	test_input: _Example_Gamepad_Test_Input
	scene: Tower_Defense_Scene_Data
	td_world_init(&scene.world, context.allocator)
	defer td_world_destroy(&scene.world)
	game_data: Example_Data
	scene.world.gold = 1000
	scene.world.selected = .Wall
	scene.cursor = {2, 9}
	scene.speed = 1

	// When A builds at the cursor
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	tile, _ := engine.world_map_get(&scene.world.tile_map, scene.cursor)
	testing.expect_value(t, tile, Td_Terrain.Wall)
	testing.expect_value(t, scene.message, "Built.")
	testing.expect(t, scene.gamepad_cursor_active, "the gamepad cursor must activate")

	// When B erases at the cursor
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Right},
	)
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	tile, _ = engine.world_map_get(&scene.world.tile_map, scene.cursor)
	testing.expect_value(t, tile, Td_Terrain.Ground)

	// When X cycles the build mode through every option
	expected_modes := [5]Td_Build_Mode{.Rapid, .Slow, .Splash, .Erase, .Wall}
	expected_messages := [5]string {
		"Rapid tower selected.",
		"Slow tower selected.",
		"Splash tower selected.",
		"Erase selected.",
		"Build wall selected.",
	}
	for index in 0 ..< len(expected_modes) {
		_example_gamepad_test_setup(
			&test_input,
			buttons_down = {engine.Gamepad_Button.Right_Face_Left},
		)
		td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
		testing.expect_value(t, scene.world.selected, expected_modes[index])
		testing.expect_value(t, scene.message, expected_messages[index])
	}

	// When Y starts the next wave
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Face_Up})
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, scene.world.wave, 1)
	testing.expect_value(t, scene.message, "Wave 1 started.")

	// When the speed buttons are pressed
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Shoulder})
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, scene.speed, 2)
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, scene.speed, 1)
	// And the lower speed clamps at 1x
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, scene.speed, 1)

	// When the speed is at the maximum and rises again
	scene.speed = TD_MAX_SPEED
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Shoulder})
	td_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, scene.speed, TD_MAX_SPEED)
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
