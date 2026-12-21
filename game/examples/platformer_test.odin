#+build !js
package game

import "../../engine"
import "core:testing"
import "core:time"

platformer_test_sources := [2]engine.Rect{{0, 0, 16, 16}, {16, 0, 16, 16}}
platformer_test_origins := [2]engine.Vec2{{8, 8}, {8, 8}}

@(private)
platformer_test_animations :: proc() -> Platformer_Player_Animations {
	animation := engine.Texture_Atlas_Animation {
		sources         = platformer_test_sources[:],
		origins         = platformer_test_origins[:],
		animation_type  = .Forward,
		animation_speed = 8,
	}
	return {idle = animation, run = animation, jump = animation, fall = animation}
}

@(private)
platformer_test_world_init :: proc(world: ^Platformer_World) {
	platformer_world_init(world, platformer_test_animations(), context.allocator)
}

@(private)
platformer_test_load_area :: proc(
	world: ^Platformer_World,
	center_tile: engine.Tile_Position,
	screen_size: engine.Vec2,
) {
	camera := engine.DEFAULT_CAMERA
	camera.target = platformer_world_tile_center(world, center_tile)
	camera.zoom = 1
	camera.visibility_padding = 0
	engine.world_map_update(&world.world_map, camera, screen_size, 0, 0)
}

@(test)
platformer_chunk_edits_persist_across_unload :: proc(t: ^testing.T) {
	// Given a loaded world with a coin, door, breakable block, and checkpoint
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, {40, 39}, {1024, 720})

	world.player.position = platformer_world_tile_center(&world, {8, 39})
	platformer_world_collect(&world)
	world.player.position = platformer_world_tile_center(&world, {52, 37})
	door_changed := platformer_world_interact(&world)
	world.player.position = platformer_world_tile_center(&world, {31, 39})
	block_changed := platformer_world_interact(&world)
	world.player.position = platformer_world_tile_center(&world, PLATFORMER_CHECKPOINT_TILE)
	platformer_world_collect(&world)

	testing.expect_value(t, world.coins, 1)
	testing.expect_value(t, door_changed, true)
	testing.expect_value(t, block_changed, true)
	testing.expect_value(t, world.has_checkpoint, true)
	testing.expect_value(t, world.checkpoints, 1)

	// When the player walks two chunks away and the camera drops the old chunks
	world.player.position = platformer_world_tile_center(&world, {90, 39})
	platformer_test_load_area(&world, {90, 39}, {160, 160})

	// And the player returns
	world.player.position = platformer_world_tile_center(&world, {40, 39})
	platformer_test_load_area(&world, {40, 39}, {1024, 720})

	// Then every edit is still in place
	coin, coin_found := platformer_world_get(&world, {8, 39}, .Objects)
	testing.expect_value(t, coin_found, true)
	testing.expect_value(t, coin, Platformer_Tile.Empty)
	door, door_found := platformer_world_get(&world, {52, 37}, .Objects)
	testing.expect_value(t, door_found, true)
	testing.expect_value(t, door, Platformer_Tile.Open_Door)
	block, block_found := platformer_world_get(&world, {30, 38}, .Objects)
	testing.expect_value(t, block_found, true)
	testing.expect_value(t, block, Platformer_Tile.Empty)
	testing.expect_value(t, world.has_checkpoint, true)
	testing.expect_value(t, world.checkpoints, 1)
}

@(test)
platformer_chunk_unload_hook_saves_and_reloads_tiles :: proc(t: ^testing.T) {
	// Given a loaded chunk with a collected coin
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, {8, 39}, {160, 160})
	coin, found := platformer_world_get(&world, {8, 39}, .Objects)
	testing.expect_value(t, found, true)
	testing.expect_value(t, coin, Platformer_Tile.Coin)
	platformer_world_set(&world, {8, 39}, .Empty, .Objects)

	// When the unload hook saves the chunk
	world.world_map.on_chunk_unload(world.world_map.chunk_unload_data, {0, 2})
	index, index_found := platformer_chunk_index(&world, {0, 2})
	testing.expect_value(t, index_found, true)
	testing.expect_value(t, world.chunks[index].saved, true)
	testing.expect_value(
		t,
		world.chunks[index].tiles[int(Platformer_Layer.Objects)][7 * PLATFORMER_CHUNK_WIDTH + 8],
		Platformer_Tile.Empty,
	)

	// And a fresh tile is written over the map
	platformer_world_set(&world, {8, 39}, .Coin, .Objects)

	// When the load hook runs, it restores the saved tiles
	world.world_map.on_chunk_load(world.world_map.chunk_load_data, {0, 2})
	reloaded, reloaded_found := platformer_world_get(&world, {8, 39}, .Objects)
	testing.expect_value(t, reloaded_found, true)
	testing.expect_value(t, reloaded, Platformer_Tile.Empty)
}

@(test)
platformer_animation_enters_idle_run_jump_and_fall :: proc(t: ^testing.T) {
	// Given a settled player on the ground
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, PLATFORMER_START_TILE, {320, 320})
	for _ in 0 ..< 5 {
		platformer_world_step(&world, {move_x = 0}, 1.0 / 60.0)
	}
	testing.expect_value(t, platformer_world_animation_state(&world), Platformer_Player_State.Idle)

	// When the player runs
	for _ in 0 ..< 3 {
		platformer_world_step(&world, {move_x = 1}, 1.0 / 60.0)
	}
	testing.expect_value(t, platformer_world_animation_state(&world), Platformer_Player_State.Run)

	// When the player jumps
	platformer_world_step(&world, {move_x = 1, jump_pressed = true}, 1.0 / 60.0)
	testing.expect_value(t, platformer_world_animation_state(&world), Platformer_Player_State.Jump)

	// When the player falls
	world.player.position.y = 600
	world.player.velocity.y = 80
	world.player.on_ground = false
	platformer_world_step(&world, {move_x = 0}, 1.0 / 60.0)
	testing.expect_value(t, platformer_world_animation_state(&world), Platformer_Player_State.Fall)
}

@(test)
platformer_one_way_platform_blocks_from_above_only :: proc(t: ^testing.T) {
	// Given a one-way platform at row 38 and a player below it
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, {22, 39}, {320, 320})
	platform_x := platformer_world_tile_center(&world, {22, 39}).x
	world.player.position = {platform_x, 630}
	world.player.velocity = {0, -100}

	// When the player moves up through the platform
	up_hit := _platformer_world_move_body_y(
		&world,
		&world.player.position,
		&world.player.velocity,
		PLATFORMER_PLAYER_HALF,
		-8,
		true,
	)

	// Then the move passes through
	testing.expect_value(t, up_hit, false)
	testing.expect_value(t, world.player.position.y, f32(622))

	// Given a player just above the platform
	world.player.position = {platform_x, 600}
	world.player.velocity = {0, 100}

	// When the player falls onto it
	down_hit := _platformer_world_move_body_y(
		&world,
		&world.player.position,
		&world.player.velocity,
		PLATFORMER_PLAYER_HALF,
		10,
		true,
	)

	// Then the platform stops the fall at its top edge
	testing.expect_value(t, down_hit, true)
	testing.expect_value(t, world.player.position.y, f32(601))
	testing.expect_value(t, world.player.velocity.y, f32(0))
}

@(test)
platformer_chunk_despawns_enemies_on_unload :: proc(t: ^testing.T) {
	// Given a loaded chunk with enemies
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, {24, 39}, {160, 160})
	testing.expect(t, world.enemy_count > 0, "a floor chunk should spawn enemies")

	// When the chunk unloads
	platformer_chunk_unload(&world, {1, 2})

	// Then its enemies are gone
	testing.expect_value(t, world.enemy_count, 0)

	// When the chunk loads again
	platformer_chunk_load(&world, {1, 2})

	// Then its enemies respawn
	testing.expect(t, world.enemy_count > 0, "a reloaded chunk should spawn enemies again")
}

@(test)
platformer_player_walks_to_the_exit :: proc(t: ^testing.T) {
	// Given a fresh world streamed around the player
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	camera := engine.DEFAULT_CAMERA
	camera.target = world.player.position
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := engine.Vec2{320, 320}
	engine.world_map_update(&world.world_map, camera, screen_size, 1, 2)

	// When the player holds right
	for _ in 0 ..< 1300 {
		platformer_world_step(&world, {move_x = 1}, 1.0 / 60.0)
		if world.finished {
			break
		}
		camera.target = world.player.position
		engine.world_map_update(&world.world_map, camera, screen_size, 1, 2)
	}

	// Then the player reaches the exit tile
	testing.expect_value(t, world.finished, true)
	testing.expect(
		t,
		world.player.position.x > PLATFORMER_WORLD_WIDTH / 2,
		"player left the start half",
	)
}

@(private)
_platformer_test_has_axis :: proc(
	action_map: engine.Input_Action_Map(Platformer_Action),
	action: Platformer_Action,
	axis: engine.Gamepad_Axis,
) -> bool {
	for binding in engine.input_get_bindings(action_map, action) {
		#partial switch source in binding {
		case engine.Input_Gamepad_Axis_Binding:
			if source.gamepad == 0 && source.axis == axis {
				return true
			}
		}
	}
	return false
}

@(private)
_platformer_test_has_button :: proc(
	action_map: engine.Input_Action_Map(Platformer_Action),
	action: Platformer_Action,
	button: engine.Gamepad_Button,
) -> bool {
	for binding in engine.input_get_bindings(action_map, action) {
		#partial switch source in binding {
		case engine.Input_Gamepad_Button_Binding:
			if source.gamepad == 0 && source.button == button {
				return true
			}
		}
	}
	return false
}

@(test)
platformer_scene_default_bindings_include_gamepad :: proc(t: ^testing.T) {
	// Given an action map
	action_map: engine.Input_Action_Map(Platformer_Action)
	engine.input_map_init(&action_map, 0.2, context.allocator)
	defer engine.input_map_destroy(&action_map)

	// When the scene applies its default bindings
	platformer_scene_bind_defaults(&action_map)

	// Then the stick and D-pad run, the face buttons act, and the shoulder restarts
	testing.expect(
		t,
		_platformer_test_has_axis(action_map, .Move_X, .Left_Stick_X),
		"Move_X must bind the left stick",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Move_X, .Left_Face_Left),
		"Move_X must bind D-pad left",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Move_X, .Left_Face_Right),
		"Move_X must bind D-pad right",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Jump, .Right_Face_Down),
		"Jump must bind the south face button",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Jump, .Left_Face_Up),
		"Jump must bind D-pad up",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Interact, .Right_Face_Left),
		"Interact must bind the west face button",
	)
	testing.expect(
		t,
		_platformer_test_has_button(action_map, .Restart, .Left_Shoulder),
		"Restart must bind the left shoulder",
	)
}

@(test)
platformer_scene_dpad_left_moves_left :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()
	// Given a gamepad holding D-pad left and a positive action axis
	test_input: _Example_Gamepad_Test_Input
	_example_gamepad_test_setup(&test_input, buttons_held = {engine.Gamepad_Button.Left_Face_Left})

	// When the move axis is read
	move_x := _platformer_scene_move_x(&test_input.input, 1)

	// Then D-pad left moves the player left
	testing.expect_value(t, move_x, f32(-1))

	// Given no D-pad held
	_example_gamepad_test_setup(&test_input)

	// When the move axis is read
	move_x = _platformer_scene_move_x(&test_input.input, 0.5)

	// Then the action axis passes through
	testing.expect_value(t, move_x, f32(0.5))
}

@(test)
platformer_chunk_and_step_cost_report :: proc(t: ^testing.T) {
	// Given a loaded world
	world: Platformer_World
	platformer_test_world_init(&world)
	defer platformer_world_destroy(&world)
	platformer_test_load_area(&world, {24, 39}, {160, 160})

	// When 60 chunk paints and a second of fixed steps run
	chunk_start := time.tick_now()
	for _ in 0 ..< 60 {
		index, _ := platformer_chunk_index(&world, {1, 2})
		world.chunks[index].saved = false
		world.enemies = {}
		world.enemy_count = 0
		platformer_chunk_load(&world, {1, 2})
	}
	chunk_ms := time.duration_seconds(time.tick_diff(chunk_start, time.tick_now())) * 1000 / 60

	step_start := time.tick_now()
	for _ in 0 ..< 60 {
		platformer_world_step(&world, {move_x = 1}, 1.0 / 60.0)
	}
	step_ms := time.duration_seconds(time.tick_diff(step_start, time.tick_now())) * 1000 / 60

	engine.logger_infof(
		"platformer pressure: chunk paint %.3f ms, fixed step %.3f ms",
		chunk_ms,
		step_ms,
	)
}
