#+build !js
package game

import "../../engine"
import "core:testing"

@(private)
_roguelike_gamepad_test_scene :: proc(scene: ^Roguelike_Scene_Data) {
	scene^ = {}
	roguelike_world_init(&scene.world, 7, context.allocator)
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			roguelike_world_set_tile(&scene.world, {col, row}, .Wall)
		}
	}
	for row in 1 ..= 5 {
		for col in 1 ..= 6 {
			roguelike_world_set_tile(&scene.world, {col, row}, .Floor)
		}
	}
	scene.world.player = {
		position = {1, 1},
		hp       = ROGUELIKE_PLAYER_HP,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	scene.world.monster_count = 0
	scene.world.stairs = {6, 1}
	roguelike_world_update_fov(&scene.world)
}

@(private)
_roguelike_gamepad_test_apply :: proc(
	state: ^engine.Engine_State,
	test_input: ^_Example_Gamepad_Test_Input,
	buttons_held: []engine.Gamepad_Button = nil,
	buttons_down: []engine.Gamepad_Button = nil,
	stick: engine.Vec2 = {},
	delta_time: f32 = 1.0 / 60.0,
) {
	_example_gamepad_test_setup(
		test_input,
		buttons_held = buttons_held,
		buttons_down = buttons_down,
	)
	test_input.state.axes[.Left_Stick_X] = stick.x
	test_input.state.axes[.Left_Stick_Y] = stick.y
	_example_gamepad_test_current = test_input.state
	state.input_manager = test_input.input
	state.time.delta = delta_time
	engine.input_script_apply(&state.input_manager, {})
}

@(test)
roguelike_gamepad_dpad_moves_on_first_frame_and_repeats :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene with the player at the edge of an open room
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input
	held := []engine.Gamepad_Button{engine.Gamepad_Button.Left_Face_Right}

	// When D-pad right is held on the first frame
	_roguelike_gamepad_test_apply(state, &test_input, buttons_held = held)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the player moves one tile immediately
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 1)

	// When the direction stays held before the repeat delay
	_roguelike_gamepad_test_apply(state, &test_input, buttons_held = held, delta_time = 0.1)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the player waits for the repeat delay
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 1)

	// When the repeat delay passes
	_roguelike_gamepad_test_apply(
		state,
		&test_input,
		buttons_held = held,
		delta_time = EXAMPLE_GAMEPAD_REPEAT_DELAY,
	)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the held direction moves one more tile
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{3, 1})
	testing.expect_value(t, scene.world.turn, 2)
}

@(test)
roguelike_gamepad_left_stick_moves_one_tile :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a player in the middle of an open room
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	scene.world.player.position = {2, 2}
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input

	// When the left stick points up
	_roguelike_gamepad_test_apply(state, &test_input, stick = {0, -0.8})
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the player moves one tile up
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 1)
}

@(test)
roguelike_gamepad_a_waits_a_turn :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a fresh scene
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input
	down := []engine.Gamepad_Button{engine.Gamepad_Button.Right_Face_Down}

	// When gamepad A is pressed
	_roguelike_gamepad_test_apply(state, &test_input, buttons_down = down)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the player waits one turn without moving
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{1, 1})
	testing.expect_value(t, scene.world.turn, 1)
	testing.expect_value(t, scene.message, "You wait one turn.")
}

@(test)
roguelike_gamepad_x_drinks_first_potion :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a hurt player with one potion
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	scene.world.player.hp = 5
	scene.world.inventory[0] = .Potion
	scene.world.inventory_count = 1
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input
	down := []engine.Gamepad_Button{engine.Gamepad_Button.Right_Face_Left}

	// When gamepad X is pressed
	_roguelike_gamepad_test_apply(state, &test_input, buttons_down = down)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the first potion heals the player and leaves the inventory
	testing.expect_value(t, scene.world.player.hp, 5 + ROGUELIKE_POTION_HEAL)
	testing.expect_value(t, scene.world.inventory_count, 0)
	testing.expect_value(t, scene.world.turn, 1)
	testing.expect_value(t, scene.message, "You drink the potion.")
}

@(test)
roguelike_gamepad_y_travels_one_step :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a player with a clear path to the stairs
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input
	down := []engine.Gamepad_Button{engine.Gamepad_Button.Right_Face_Up}

	// When gamepad Y is pressed
	_roguelike_gamepad_test_apply(state, &test_input, buttons_down = down)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the player travels one step toward the stairs
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 1)
}

@(test)
roguelike_gamepad_lb_restarts_floor :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a floor with progress and an inventory selection
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	defer roguelike_world_destroy(&scene.world)
	scene.world.turn = 5
	scene.inventory_selected = 1
	scene.move_repeat_timer = 0.05
	scene.message = "old"
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input
	down := []engine.Gamepad_Button{engine.Gamepad_Button.Left_Shoulder}

	// When LB is pressed
	_roguelike_gamepad_test_apply(state, &test_input, buttons_down = down)
	roguelike_scene_update(&scene_data, &game_data, state)

	// Then the floor restarts with cleared progress
	testing.expect_value(t, scene.world.turn, 0)
	testing.expect_value(t, scene.inventory_selected, 0)
	testing.expect_value(t, scene.move_repeat_timer, f32(0))
	testing.expect_value(t, scene.message, "A new floor. Find the stairs.")
}

@(test)
roguelike_keyboard_controls_still_work_with_gamepad_support :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a fresh scene and a connected gamepad with no buttons pressed
	scene_data: Example_Scene_Data = Roguelike_Scene_Data{}
	scene := &scene_data.(Roguelike_Scene_Data)
	_roguelike_gamepad_test_scene(scene)
	scene.world.player.position = {2, 2}
	defer roguelike_world_destroy(&scene.world)
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	test_input: _Example_Gamepad_Test_Input

	// When W is pressed
	_roguelike_gamepad_test_apply(state, &test_input)
	engine.input_script_apply(&state.input_manager, {}, pressed = {.W})
	roguelike_scene_update(&scene_data, &game_data, state)
	// Then the player moves up
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 1)

	// When Space is pressed
	_roguelike_gamepad_test_apply(state, &test_input)
	engine.input_script_apply(&state.input_manager, {}, pressed = {.Space})
	roguelike_scene_update(&scene_data, &game_data, state)
	// Then the player waits
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{2, 1})
	testing.expect_value(t, scene.world.turn, 2)
	testing.expect_value(t, scene.message, "You wait one turn.")

	// When I is pressed with a potion in the first slot
	scene.world.player.hp = 5
	scene.world.inventory[0] = .Potion
	scene.world.inventory_count = 1
	_roguelike_gamepad_test_apply(state, &test_input)
	engine.input_script_apply(&state.input_manager, {}, pressed = {.I})
	roguelike_scene_update(&scene_data, &game_data, state)
	// Then the player drinks the potion
	testing.expect_value(t, scene.world.player.hp, 5 + ROGUELIKE_POTION_HEAL)
	testing.expect_value(t, scene.world.inventory_count, 0)
	testing.expect_value(t, scene.world.turn, 3)

	// When T is pressed
	_roguelike_gamepad_test_apply(state, &test_input)
	engine.input_script_apply(&state.input_manager, {}, pressed = {.T})
	roguelike_scene_update(&scene_data, &game_data, state)
	// Then the player travels one step
	testing.expect_value(t, scene.world.player.position, engine.Tile_Position{3, 1})
	testing.expect_value(t, scene.world.turn, 4)

	// When R is pressed
	_roguelike_gamepad_test_apply(state, &test_input)
	engine.input_script_apply(&state.input_manager, {}, pressed = {.R})
	roguelike_scene_update(&scene_data, &game_data, state)
	// Then the floor restarts
	testing.expect_value(t, scene.world.turn, 0)
	testing.expect_value(t, scene.message, "A new floor. Find the stairs.")
}
