#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

@(test)
rts_group_order_builds_one_flow_field :: proc(t: ^testing.T) {
	// Given every player unit selected on the starting side of the wall
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	selected := rts_world_select_box(&world, {0, 0}, {f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)})
	testing.expect_value(t, selected, RTS_UNITS_PER_SIDE)
	builds_before := world.flow_builds

	// When the group receives one move order on the far side of the wall
	target := engine.Vec2{f32((RTS_WALL_COLUMN + 3) * RTS_TILE_SIZE), f32(4 * RTS_TILE_SIZE)}
	assigned := rts_world_command_move(&world, target)
	testing.expect_value(t, assigned, selected)

	// Then the order built one field and every route follows it through a gap
	testing.expect_value(t, world.flow_builds, builds_before + 1)
	testing.expect_value(t, world.flow.width, RTS_MAP_WIDTH)
	testing.expect_value(t, world.flow.height, RTS_MAP_HEIGHT)
	used_gap := false
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team != .Player || !unit.selected || unit.hp <= 0 {
			continue
		}
		testing.expectf(t, unit.path_len > 1, "unit %d must get a route", index)
		for path_index in 0 ..< unit.path_len {
			tile := unit.path[path_index]
			testing.expectf(
				t,
				rts_tile_walkable(&world.tile_map, tile),
				"unit %d path tile %v must be walkable",
				index,
				tile,
			)
			if tile.x == RTS_WALL_COLUMN &&
			   (tile.y < RTS_WAVE_GAP_ROW || tile.y >= RTS_MAP_HEIGHT - RTS_WAVE_GAP_ROW) {
				used_gap = true
			}
			if path_index + 1 < unit.path_len {
				direction, found := engine.pathfinding_flow_field_direction(world.flow, tile)
				testing.expect(t, found, "every path tile must read from the field")
				testing.expect_value(t, direction, unit.path[path_index + 1])
			}
		}
	}
	testing.expect(t, used_gap, "a group route must use a wall gap")

	// When the group moves for ten simulated seconds
	for _ in 0 ..< 600 {
		rts_world_step(&world, 1.0 / 60.0)
	}

	// Then no step rebuilt the field and the group crossed the wall on foot
	testing.expect_value(t, world.flow_builds, builds_before + 1)
	crossed := false
	for unit in world.units[:world.unit_count] {
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		testing.expectf(
			t,
			rts_world_position_walkable(&world, unit.position),
			"unit at %v must stay on ground",
			unit.position,
		)
		if unit.position.x > f32(RTS_WALL_COLUMN * RTS_TILE_SIZE) {
			crossed = true
		}
	}
	testing.expect(t, crossed, "the group must cross the wall through a gap")
}

@(test)
rts_minimap_markers_and_camera_rect :: proc(t: ^testing.T) {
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

	// When the fill runs with a camera view in the open bottom-right corner
	view := engine.Rect {
		f32(20 * RTS_TILE_SIZE),
		f32(24 * RTS_TILE_SIZE),
		f32(4 * RTS_TILE_SIZE),
		f32(2 * RTS_TILE_SIZE),
	}
	rts_world_fill_minimap(&world, &minimap, view)

	// Then both team markers are still painted
	player_seen := false
	enemy_seen := false
	for pixel in minimap.pixels {
		if pixel == RTS_MINIMAP_PLAYER_COLOR {
			player_seen = true
		}
		if pixel == RTS_MINIMAP_ENEMY_COLOR {
			enemy_seen = true
		}
	}
	testing.expect(t, player_seen, "the minimap must show player units")
	testing.expect(t, enemy_seen, "the minimap must show enemy units")

	// And the camera rectangle covers the tiles under the view
	for x in 20 ..= 23 {
		testing.expect_value(t, minimap.pixels[24 * minimap.width + x], RTS_MINIMAP_CAMERA_COLOR)
		testing.expect_value(t, minimap.pixels[25 * minimap.width + x], RTS_MINIMAP_CAMERA_COLOR)
	}
	for y in 24 ..= 25 {
		testing.expect_value(t, minimap.pixels[y * minimap.width + 20], RTS_MINIMAP_CAMERA_COLOR)
		testing.expect_value(t, minimap.pixels[y * minimap.width + 23], RTS_MINIMAP_CAMERA_COLOR)
	}

	// And the first player unit keeps its own marker pixel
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

@(private)
rts_test_set_axis :: proc(
	test_input: ^_Example_Gamepad_Test_Input,
	axis: engine.Gamepad_Axis,
	value: f32,
) {
	test_input.state.axes[axis] = value
	_example_gamepad_test_current = test_input.state
}

@(test)
rts_camera_pan_reads_left_stick_and_keyboard :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a camera at the map center and a left stick pushed right
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	rts_test_set_axis(&test_input, .Left_Stick_X, 1)
	state := new(engine.Engine_State)
	defer free(state)
	state.input_manager.scripted_input_active = true
	state.camera.target = {f32(RTS_WORLD_WIDTH) / 2, f32(RTS_WORLD_HEIGHT) / 2}
	state.time.delta = 1.0 / 60.0
	start := state.camera.target

	// When the camera pans
	rts_scene_pan_camera(state)

	// Then the left stick moves the camera at the keyboard pan speed
	expected := start.x + RTS_CAMERA_PAN_SPEED * state.time.delta
	testing.expectf(t, abs(state.camera.target.x - expected) < 0.01, "x: %v", state.camera.target)
	testing.expectf(t, abs(state.camera.target.y - start.y) < 0.01, "y: %v", state.camera.target)

	// When the gamepad is idle and the D key is held
	_example_gamepad_test_setup(&test_input)
	state.camera.target = start
	engine.input_script_apply(&state.input_manager, {.D})
	rts_scene_pan_camera(state)

	// Then the keyboard still pans the camera
	testing.expectf(t, abs(state.camera.target.x - expected) < 0.01, "x: %v", state.camera.target)
}

@(test)
rts_camera_zoom_uses_triggers_and_clamps :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene zoom and no trigger input
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input)
	scene: Rts_Scene_Data
	scene.camera_zoom = 0.7

	// When the zoom updates with no trigger
	zoom := rts_scene_apply_gamepad_zoom(&scene, &test_input.input, 1.0 / 60.0)

	// Then the zoom stays at the fit value
	testing.expectf(t, abs(zoom - 0.7) < 0.001, "zoom: %v", zoom)

	// When the right trigger is held
	rts_test_set_axis(&test_input, .Right_Trigger, 1)
	zoom = rts_scene_apply_gamepad_zoom(&scene, &test_input.input, 1.0 / 60.0)

	// Then the zoom rises by the trigger step
	expected := f32(0.7 + RTS_ZOOM_SPEED / 60.0)
	testing.expectf(t, abs(zoom - expected) < 0.001, "zoom: %v", zoom)

	// When a long right trigger press needs clamping
	zoom = rts_scene_apply_gamepad_zoom(&scene, &test_input.input, 100)
	// Then the zoom stops at the upper limit
	testing.expect_value(t, zoom, f32(RTS_ZOOM_MAX))

	// When the left trigger is held for a long time
	rts_test_set_axis(&test_input, .Right_Trigger, 0)
	rts_test_set_axis(&test_input, .Left_Trigger, 1)
	zoom = rts_scene_apply_gamepad_zoom(&scene, &test_input.input, 100)
	// Then the zoom stops at the lower limit
	testing.expect_value(t, zoom, f32(RTS_ZOOM_MIN))
}

@(test)
rts_gamepad_cursor_moves_in_tile_steps_and_clamps :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene cursor and the D-pad held left
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})
	scene: Rts_Scene_Data
	scene.gamepad_cursor = {320, 240}

	// When the cursor updates once
	rts_scene_update_gamepad_cursor(&scene, &test_input.input, 1.0 / 60.0)

	// Then it moves one tile left and marks the cursor active
	testing.expect_value(t, scene.gamepad_cursor.x, f32(320 - RTS_TILE_SIZE))
	testing.expect_value(t, scene.gamepad_cursor.y, f32(240))
	testing.expect(t, scene.gamepad_cursor_active, "the gamepad cursor must activate")

	// When the direction is still held inside the repeat delay
	rts_scene_update_gamepad_cursor(&scene, &test_input.input, 0.1)
	// Then the cursor does not move again yet
	testing.expect_value(t, scene.gamepad_cursor.x, f32(320 - RTS_TILE_SIZE))

	// When the repeat delay passes
	rts_scene_update_gamepad_cursor(&scene, &test_input.input, EXAMPLE_GAMEPAD_REPEAT_DELAY)
	// Then the cursor moves one more tile left
	testing.expect_value(t, scene.gamepad_cursor.x, f32(320 - RTS_TILE_SIZE * 2))

	// Given a cursor in the top-left corner
	scene.gamepad_cursor = {0, 0}
	scene.gamepad_nav = {}
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Up})
	// When the cursor tries to move past the map edge
	rts_scene_update_gamepad_cursor(&scene, &test_input.input, 1.0 / 60.0)
	// Then it clamps to the world bounds
	testing.expect_value(t, scene.gamepad_cursor, engine.Vec2{0, 0})
}

@(test)
rts_gamepad_cursor_selects_orders_and_clears :: proc(t: ^testing.T) {
	// Given a world with the starting units and a cursor near the first player unit
	scene: Rts_Scene_Data
	rts_world_init(&scene.world, context.allocator)
	defer rts_world_destroy(&scene.world)
	unit_position := scene.world.units[0].position
	cursor := unit_position + engine.Vec2{40, 0}

	// When a tiny cursor box selects at the cursor
	selected := rts_scene_select_cursor_box(&scene, cursor, cursor)
	// Then the nearest player unit is selected
	testing.expect_value(t, selected, 1)
	testing.expect(t, scene.world.units[0].selected, "the nearest player unit must select")

	// When a cursor box covers the starting group
	selected = rts_scene_select_cursor_box(
		&scene,
		{f32(2 * RTS_TILE_SIZE), f32(5 * RTS_TILE_SIZE)},
		{f32(8 * RTS_TILE_SIZE), f32(17 * RTS_TILE_SIZE)},
	)
	// Then every player unit is selected
	testing.expect_value(t, selected, RTS_UNITS_PER_SIDE)

	// When the cursor orders a move to open ground
	ordered, attacked := rts_scene_order_at(&scene, {900, 480})
	// Then the selected units move and do not attack
	testing.expect_value(t, ordered, RTS_UNITS_PER_SIDE)
	testing.expect_value(t, attacked, false)
	testing.expect_value(t, scene.world.units[0].order, Rts_Order.Move)

	// When the cursor orders on an enemy
	enemy_index := -1
	for index in 0 ..< scene.world.unit_count {
		if scene.world.units[index].team == .Enemy {
			enemy_index = index
			break
		}
	}
	testing.expect(t, enemy_index >= 0, "an enemy unit must exist")
	ordered, attacked = rts_scene_order_at(&scene, scene.world.units[enemy_index].position)
	// Then the selected units attack that enemy
	testing.expect_value(t, ordered, RTS_UNITS_PER_SIDE)
	testing.expect_value(t, attacked, true)
	testing.expect_value(t, scene.world.units[0].order, Rts_Order.Attack)
	testing.expect_value(t, scene.world.units[0].attack_target, enemy_index)

	// When B clears the selection
	rts_scene_clear_selection(&scene)
	// Then no unit stays selected
	testing.expect_value(t, rts_world_selected_count(&scene.world), 0)
	testing.expect_value(t, scene.message, "Selection cleared.")

	// When the wave helper runs
	sent := rts_scene_send_wave(&scene)
	// Then the enemy wave starts
	testing.expect(t, sent, "the wave must start")
	testing.expect(t, scene.world.wave_sent, "the world must mark the wave sent")
	testing.expect_value(t, scene.message, "The enemy wave is moving.")
}

@(test)
rts_gamepad_action_buttons_select_order_clear_and_send_wave :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a world and a cursor near the first player unit
	test_input: _Example_Gamepad_Test_Input
	scene: Rts_Scene_Data
	rts_world_init(&scene.world, context.allocator)
	defer rts_world_destroy(&scene.world)
	game_data: Example_Data
	scene.gamepad_cursor = scene.world.units[0].position + engine.Vec2{40, 0}

	// When A goes down and then up
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Down},
	)
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect(t, scene.gamepad_dragging, "A must start a cursor drag box")
	testing.expect(t, scene.gamepad_cursor_active, "A must activate the cursor")
	_example_gamepad_test_setup(&test_input, buttons_up = {engine.Gamepad_Button.Right_Face_Down})
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)

	// Then the nearest player unit is selected
	testing.expect_value(t, rts_world_selected_count(&scene.world), 1)
	testing.expect(t, scene.world.units[0].selected, "the nearest unit must select")
	testing.expect_value(t, scene.message, "1 unit(s) selected.")

	// When X orders a move at the cursor
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Left},
	)
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	// Then the selected unit receives a move order
	testing.expect_value(t, scene.world.units[0].order, Rts_Order.Move)
	testing.expect_value(t, scene.message, "1 unit(s) moving.")

	// When B clears the selection
	_example_gamepad_test_setup(
		&test_input,
		buttons_down = {engine.Gamepad_Button.Right_Face_Right},
	)
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, rts_world_selected_count(&scene.world), 0)

	// When LB selects all units
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Left_Shoulder})
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect_value(t, rts_world_selected_count(&scene.world), RTS_UNITS_PER_SIDE)

	// When Y sends the wave
	_example_gamepad_test_setup(&test_input, buttons_down = {engine.Gamepad_Button.Right_Face_Up})
	rts_scene_handle_gamepad_actions(&scene, &test_input.input, &game_data)
	testing.expect(t, scene.world.wave_sent, "Y must send the wave")
	testing.expect_value(t, scene.message, "The enemy wave is moving.")
}

@(test)
rts_flow_field_build_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a world and a goal on the far side of the wall
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	goals := [1]engine.Tile_Position{{RTS_MAP_WIDTH - 4, RTS_MAP_HEIGHT / 2}}
	rebuilds := 40

	// When the group field is rebuilt forty times
	start := time.tick_now()
	for _ in 0 ..< rebuilds {
		rts_world_rebuild_flow(&world, goals[:])
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(rebuilds)

	// Then one rebuild stays under the 4 ms RTS budget
	fmt.printfln("rts flow field build: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 4.0, "rts flow field build: %.4f ms", average_ms)
}
