#+build !js
package game

import "../../engine"
import "core:testing"

@(private)
_auto_chess_gamepad_test_step :: proc(
	scene_data: ^Example_Scene_Data,
	game_data: ^Example_Data,
	state: ^engine.Engine_State,
	test_input: ^_Example_Gamepad_Test_Input,
	buttons_held: []engine.Gamepad_Button = nil,
	buttons_down: []engine.Gamepad_Button = nil,
) {
	_example_gamepad_test_setup(test_input, buttons_held, buttons_down)
	state.input_manager = test_input.input
	auto_chess_scene_update(scene_data, game_data, state)
}

@(test)
auto_chess_gamepad_moves_cursor_and_locks_camera :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a fresh auto chess scene
	scene_data: Example_Scene_Data = Auto_Chess_Scene_Data{}
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	auto_chess_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Auto_Chess_Scene_Data)
	testing.expect_value(t, scene.cursor_row, 5)
	testing.expect_value(t, scene.cursor_col, 3)

	// Given a previous scene camera and a held D-pad down direction
	test_input: _Example_Gamepad_Test_Input
	state.camera.mode = .Follow
	state.camera.target = {120, -40}
	state.camera.zoom = 2
	state.time.delta = 1.0 / 60.0
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_held = {.Left_Face_Down},
	)

	// Then the cursor steps once and the camera resets to the board view
	testing.expect_value(t, scene.cursor_row, 6)
	testing.expect_value(t, scene.cursor_col, 3)
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Static)
	testing.expect_value(t, state.camera.target, engine.Vec2{0, 0})
	testing.expect_value(t, state.camera.zoom, f32(1))

	// When the held direction repeats after the delay
	state.time.delta = EXAMPLE_GAMEPAD_REPEAT_DELAY
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_held = {.Left_Face_Down},
	)
	// Then the cursor steps again
	testing.expect_value(t, scene.cursor_row, 7)

	// When the cursor tries to leave the board
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_held = {.Left_Face_Down},
	)
	testing.expect_value(t, scene.cursor_row, 7)
	_auto_chess_scene_move_cursor(scene, -20, -20)
	testing.expect_value(t, scene.cursor_row, 0)
	testing.expect_value(t, scene.cursor_col, 0)
	_auto_chess_scene_move_cursor(scene, 20, 20)
	testing.expect_value(t, scene.cursor_row, AC_BOARD_SIZE - 1)
	testing.expect_value(t, scene.cursor_col, AC_BOARD_SIZE - 1)
}

@(test)
auto_chess_gamepad_buys_selects_and_places_on_cursor :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a fresh scene and a fake gamepad
	scene_data: Example_Scene_Data = Auto_Chess_Scene_Data{}
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.time.delta = 1.0 / 60.0
	auto_chess_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Auto_Chess_Scene_Data)
	rules := &scene.rules
	test_input: _Example_Gamepad_Test_Input

	// When X is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Left},
	)
	// Then the first shop offer is bought
	testing.expect_value(t, rules.gold, AC_START_GOLD - AC_UNIT_COST)
	testing.expect_value(t, rules.bench_count, 1)
	testing.expect(t, rules.shop_sold[0], "the first shop offer is sold")
	testing.expect_value(t, scene.message, "Unit bought. Pick it on the bench, then a cell.")

	// When A is pressed with no bench selection
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Down},
	)
	// Then the first bench unit is selected
	testing.expect_value(t, rules.selected_bench, 0)
	testing.expect_value(t, rules.bench_count, 1)

	// When B is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Right},
	)
	// Then the bench selection clears
	testing.expect_value(t, rules.selected_bench, -1)
	testing.expect_value(t, scene.message, "Bench selection cleared.")

	// When A selects the bench unit and then A places it at the cursor
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Down},
	)
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Down},
	)
	// Then the unit stands on the cursor cell
	testing.expect_value(t, rules.bench_count, 0)
	testing.expect_value(t, rules.selected_bench, -1)
	testing.expect(t, ac_rules_unit_at(rules, 5, 3) >= 0, "the unit is on the cursor cell")
	testing.expect_value(t, scene.message, "Unit placed.")
}

@(test)
auto_chess_gamepad_cycles_bench_rerolls_and_starts_rounds :: proc(t: ^testing.T) {
	_example_gamepad_test_lock()
	defer _example_gamepad_test_unlock()

	// Given a scene with two bench units
	scene_data: Example_Scene_Data = Auto_Chess_Scene_Data{}
	game_data: Example_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.time.delta = 1.0 / 60.0
	auto_chess_scene_init(&scene_data, &game_data, context.allocator)
	scene := &scene_data.(Auto_Chess_Scene_Data)
	rules := &scene.rules
	test_input: _Example_Gamepad_Test_Input
	testing.expect(t, ac_rules_buy(rules, 0), "first bench buy succeeds")
	testing.expect(t, ac_rules_buy(rules, 1), "second bench buy succeeds")
	rules.selected_bench = -1

	// When the next bench button is pressed three times
	for expected in ([3]int{0, 1, 0}) {
		_auto_chess_gamepad_test_step(
			&scene_data,
			&game_data,
			state,
			&test_input,
			buttons_down = {.Right_Trigger},
		)
		testing.expect_value(t, rules.selected_bench, expected)
	}
	// When the previous bench button is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Left_Shoulder},
	)
	// Then the bench selection wraps backwards
	testing.expect_value(t, rules.selected_bench, 1)

	// When Y is pressed
	gold_before := rules.gold
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Up},
	)
	// Then the shop rerolls and costs gold
	testing.expect_value(t, rules.gold, gold_before - AC_REROLL_COST)
	testing.expect(t, !rules.shop_sold[0] && !rules.shop_sold[1] && !rules.shop_sold[2])
	testing.expect_value(t, scene.message, "Shop rerolled.")

	// When the right shoulder is pressed with no player unit placed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Shoulder},
	)
	// Then the battle does not start
	testing.expect_value(t, rules.phase, AC_Phase.Buy)
	testing.expect_value(t, scene.message, "Place at least one unit first.")

	// Given one player unit is placed
	rules.selected_bench = 0
	testing.expect_value(t, ac_rules_place(rules, 5, 3), AC_Place_Error.Ok)

	// When the right shoulder is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Shoulder},
	)
	// Then the battle starts
	testing.expect_value(t, rules.phase, AC_Phase.Battle)
	testing.expect_value(t, scene.message, "Battle running.")

	// Given the battle reaches the result phase
	ac_rules_resolve(rules)
	testing.expect_value(t, rules.phase, AC_Phase.Result)
	seed_before := rules.seed

	// When the right shoulder is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Shoulder},
	)
	// Then a new seeded buy phase starts
	testing.expect_value(t, rules.phase, AC_Phase.Buy)
	testing.expect_value(t, rules.seed, seed_before + 1)
	testing.expect_value(t, rules.gold, AC_START_GOLD)
	testing.expect_value(t, scene.message, "New round. Buy and place units.")

	// Given the result phase again
	rules.phase = .Result
	// When A is pressed
	_auto_chess_gamepad_test_step(
		&scene_data,
		&game_data,
		state,
		&test_input,
		buttons_down = {.Right_Face_Down},
	)
	// Then A also starts a new round
	testing.expect_value(t, rules.phase, AC_Phase.Buy)
	testing.expect_value(t, rules.seed, seed_before + 2)
}
