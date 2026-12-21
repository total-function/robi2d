#+build !js
package game_test

import "../../engine"
import "core:testing"

@(test)
game_repro_round_trips_and_reloads_into_the_same_scene :: proc(t: ^testing.T) {
	// Given a scene manager with Start and End scenes registered and active in End
	data: Game_Data
	state := new(engine.Engine_State)
	defer free(state)
	engine.arena_init(&state.scene_arena)
	defer engine.arena_destroy(&state.scene_arena)
	engine.scene_manager_init(&data.scene_manager, &data)
	defer engine.scene_manager_destroy(&data.scene_manager)
	engine.scene_manager_add_scene(&data.scene_manager, .Start, start_scene_create())
	engine.scene_manager_add_scene(&data.scene_manager, .End, end_scene_create())
	engine.scene_manager_switch_scene_instant(&data.scene_manager, .End, state)

	state.camera.target = {140, -90}
	state.camera.zoom = 1.75
	state.camera.rotation = 0.25
	state.camera.mode = .Interactive
	data.post_process_enabled = false

	// When the repro state is collected, encoded, decoded, and applied after switching away
	captured := game_repro_collect(&data, state)
	bytes, encode_err := engine.save_encode(captured, REPRO_VERSION, context.temp_allocator)
	defer delete(bytes, context.temp_allocator)
	testing.expect(t, engine.save_error_ok(encode_err))

	engine.scene_manager_switch_scene_instant(&data.scene_manager, .Start, state)
	state.camera.target = {}
	state.camera.zoom = 1
	state.camera.rotation = 0
	state.camera.mode = .Static
	data.post_process_enabled = true

	decoded: Game_Repro_State
	version, decode_err := engine.save_decode(
		bytes,
		&decoded,
		REPRO_VERSION,
		context.temp_allocator,
	)
	testing.expect(t, engine.save_error_ok(decode_err))
	testing.expect_value(t, version, u32(REPRO_VERSION))
	game_repro_apply(decoded, &data, state)

	// Then the manager reloads into the saved scene with the saved camera and shared state
	active_id, found := data.scene_manager.current_scene_id.?
	testing.expect_value(t, found, true)
	testing.expect_value(t, active_id, Game_Scene_Id.End)
	testing.expect_value(t, state.camera.target, engine.Vec2{140, -90})
	testing.expect_value(t, state.camera.zoom, f32(1.75))
	testing.expect_value(t, state.camera.rotation, f32(0.25))
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Interactive)
	testing.expect_value(t, data.post_process_enabled, false)
}

@(test)
game_test_back_actions_preserve_menu_behavior :: proc(t: ^testing.T) {
	// Given a Start menu, an End menu, a modal, and a gameplay scene
	// When the back action is chosen
	// Then Start quits, End returns to Start, and gameplay leaves back alone
	testing.expect_value(t, _game_test_menu_back_action(.Start, false), _Game_Test_Menu_Back.Quit)
	testing.expect_value(
		t,
		_game_test_menu_back_action(.End, false),
		_Game_Test_Menu_Back.To_Start,
	)
	testing.expect_value(
		t,
		_game_test_menu_back_action(.Test, true),
		_Game_Test_Menu_Back.Close_Modal,
	)
	testing.expect_value(t, _game_test_menu_back_action(.Test, false), _Game_Test_Menu_Back.None)
}

@(test)
game_test_quit_action_respects_ui_consumption :: proc(t: ^testing.T) {
	// Given a Game_Data action map with the default Quit binding
	data := new(Game_Data)
	defer free(data)
	engine.input_map_init(&data.action_map)
	defer engine.input_map_destroy(&data.action_map)
	game_action_bind_defaults(&data.action_map)
	state := new(engine.Engine_State)
	defer free(state)

	// When Escape arrives without being consumed
	engine.input_script_apply(&state.input_manager, {}, pressed = {.Escape})
	// Then the Quit action fires
	testing.expect(
		t,
		engine.input_action_went_down(
			data.action_map,
			&state.input_manager,
			.Global,
			Game_Action.Quit,
		),
		"expected Quit on unconsumed Escape",
	)

	// When Escape is consumed by the UI first
	engine.input_script_apply(&state.input_manager, {}, pressed = {.Escape})
	engine.input_consume_peripheral_event(&state.input_manager, .Keyboard)
	// Then the Quit action does not fire
	testing.expect(
		t,
		!engine.input_action_went_down(
			data.action_map,
			&state.input_manager,
			.Global,
			Game_Action.Quit,
		),
		"expected Quit to wait for UI consumption",
	)
}
