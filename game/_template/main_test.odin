#+build !js
package game

import "core:testing"
import "robi2d:engine"

@(private)
_expect_scene_callbacks :: proc(
	t: ^testing.T,
	scene: engine.Scene(Game_Scene_Data, Game_Data),
	name: string,
) {
	testing.expectf(t, scene.scene_init != nil, "%s scene_init", name)
	testing.expectf(t, scene.scene_update != nil, "%s scene_update", name)
	testing.expectf(t, scene.scene_draw != nil, "%s scene_draw", name)
	testing.expectf(t, scene.scene_destroy != nil, "%s scene_destroy", name)
}

@(private)
_expect_binding :: proc(
	t: ^testing.T,
	bindings: []engine.Input_Binding,
	expected: engine.Input_Binding,
) {
	found := false
	for binding in bindings {
		if binding == expected {
			found = true
		}
	}
	testing.expect(t, found, "expected default binding is missing")
}

@(test)
template_wires_every_scene_callback :: proc(t: ^testing.T) {
	_expect_scene_callbacks(t, menu_scene_create(), "menu")
	_expect_scene_callbacks(t, play_scene_create(), "play")
}

@(test)
template_camera_map_binds_keyboard_and_gamepad :: proc(t: ^testing.T) {
	// Given an empty camera action map
	camera_action_map: engine.Input_Action_Map(engine.Input_Camera_Action)
	engine.input_map_init(&camera_action_map)
	defer engine.input_map_destroy(&camera_action_map)

	// When the default camera bindings are added
	game_camera_bind_defaults(&camera_action_map)

	// Then keyboard and gamepad bindings cover move, rotate, and zoom
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Move_X),
		engine.input_keyboard_binding(.D),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Move_X),
		engine.input_gamepad_axis_binding(0, .Left_Stick_X),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Move_Y),
		engine.input_gamepad_axis_binding(0, .Left_Stick_Y),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Rotate),
		engine.input_keyboard_binding(.Z),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Rotate),
		engine.input_gamepad_axis_binding(0, .Right_Stick_X, direction = -1),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Zoom_In),
		engine.input_gamepad_button_binding(0, .Right_Shoulder),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(camera_action_map, .Zoom_Out),
		engine.input_gamepad_button_binding(0, .Left_Shoulder),
	)
}

@(test)
template_pause_and_quit_keep_gamepad_bindings :: proc(t: ^testing.T) {
	// Given an action map with the default game bindings
	action_map: engine.Input_Action_Map(Game_Action)
	engine.input_map_init(&action_map)
	defer engine.input_map_destroy(&action_map)
	game_action_bind_defaults(&action_map)

	// Then pause and quit keep their keyboard and gamepad bindings
	_expect_binding(
		t,
		engine.input_get_bindings(action_map, .Pause),
		engine.input_keyboard_binding(.P),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(action_map, .Pause),
		engine.input_gamepad_button_binding(0, .Middle_Face_Right),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(action_map, .Quit),
		engine.input_keyboard_binding(.Escape),
	)
	_expect_binding(
		t,
		engine.input_get_bindings(action_map, .Quit),
		engine.input_gamepad_button_binding(0, .Middle_Face_Left),
	)
}

@(test)
template_panels_close_on_ui_back :: proc(t: ^testing.T) {
	// Given an open settings panel in the menu
	menu_data: Game_Scene_Data = Menu_Scene_Data {
		show_settings = true,
	}
	game_data: Game_Data
	engine_state := new(engine.Engine_State)
	defer free(engine_state)
	engine_state.ui.ctx.nav_back_pressed = true

	// When the menu scene updates
	menu_scene_update(&menu_data, &game_data, engine_state)

	// Then the panel closes instead of quitting
	menu := &menu_data.(Menu_Scene_Data)
	testing.expect_value(t, menu.show_settings, false)
	testing.expect_value(t, game_data.quit_requested, false)

	// Given a paused play scene with settings open
	play_data: Game_Scene_Data = Play_Scene_Data {
		paused        = true,
		show_settings = true,
	}
	engine_state.ui.ctx.nav_back_pressed = true
	game_data.quit_requested = false

	// When the play scene updates
	play_scene_update(&play_data, &game_data, engine_state)

	// Then only the settings panel closes
	play := &play_data.(Play_Scene_Data)
	testing.expect_value(t, play.show_settings, false)
	testing.expect_value(t, play.paused, true)
	testing.expect_value(t, game_data.quit_requested, false)

	// And a second back press resumes the paused game
	engine_state.ui.ctx.nav_back_pressed = true
	play_scene_update(&play_data, &game_data, engine_state)
	// Then the pause panel closes without quitting
	testing.expect_value(t, play.paused, false)
	testing.expect_value(t, game_data.quit_requested, false)
}

@(test)
template_rebind_captures_and_cancels_real_input :: proc(t: ^testing.T) {
	// Given an action map with default bindings and a Pause rebind waiting
	game_data: Game_Data
	engine.input_map_init(&game_data.action_map)
	defer engine.input_map_destroy(&game_data.action_map)
	game_action_bind_defaults(&game_data.action_map)
	engine_state := new(engine.Engine_State)
	defer free(engine_state)
	defer {
		settings_rebind_action = nil
		settings_message = ""
	}

	settings_rebind_action = .Pause
	settings_message = ""
	key_events := [1]engine.Event{engine.Event_Key_Went_Down{key = .K}}
	engine_state.input_manager.events = key_events[:]
	engine_state.input_manager.held_modifiers = {}
	engine_state.input_manager.peripheral_events_to_process = {.Keyboard}

	// When the next key is captured
	settings_update(&game_data, engine_state)

	// Then Pause is rebound to K and the rebind ends
	testing.expect(t, settings_rebind_action == nil, "expected the rebind to finish")
	pause_bindings := engine.input_get_bindings(game_data.action_map, .Pause)
	found := false
	for binding in pause_bindings {
		if binding == engine.Input_Binding(engine.input_keyboard_binding(.K)) {
			found = true
		}
	}
	testing.expect(t, found, "expected Pause to bind to K")

	// Given a rebind waiting for Pause and an Escape key press
	settings_rebind_action = .Pause
	settings_message = ""
	pause_count_before := len(pause_bindings)
	escape_events := [1]engine.Event{engine.Event_Key_Went_Down{key = .Escape}}
	engine_state.input_manager.events = escape_events[:]
	engine_state.input_manager.peripheral_events_to_process = {.Keyboard}

	// When the key is captured
	settings_update(&game_data, engine_state)

	// Then Escape cancels without changing the bindings
	testing.expect(t, settings_rebind_action == nil, "expected Escape to cancel the rebind")
	testing.expect_value(t, settings_message, "Rebind cancelled.")
	testing.expect_value(
		t,
		len(engine.input_get_bindings(game_data.action_map, .Pause)),
		pause_count_before,
	)
}

@(test)
template_pause_action_respects_consumed_keyboard_input :: proc(t: ^testing.T) {
	// Given a play scene with default Pause bindings and consumed P input
	game_data: Game_Data
	engine.input_map_init(&game_data.action_map)
	defer engine.input_map_destroy(&game_data.action_map)
	game_action_bind_defaults(&game_data.action_map)
	engine_state := new(engine.Engine_State)
	defer free(engine_state)
	play_data: Game_Scene_Data = Play_Scene_Data{}
	engine.input_script_apply(&engine_state.input_manager, {}, pressed = {.P})
	engine.input_consume_peripheral_event(&engine_state.input_manager, .Keyboard)

	// When the scene update runs
	play_scene_update(&play_data, &game_data, engine_state)

	// Then the consumed press does not toggle pause
	play := &play_data.(Play_Scene_Data)
	testing.expect_value(t, play.paused, false)
}

@(test)
template_unconsumed_pause_key_toggles_pause :: proc(t: ^testing.T) {
	// Given a play scene with default Pause bindings and a scripted P press
	game_data: Game_Data
	engine.input_map_init(&game_data.action_map)
	defer engine.input_map_destroy(&game_data.action_map)
	game_action_bind_defaults(&game_data.action_map)
	engine_state := new(engine.Engine_State)
	defer free(engine_state)
	play_data: Game_Scene_Data = Play_Scene_Data{}

	// When P is pressed while the UI did not consume the keyboard
	engine.input_script_apply(&engine_state.input_manager, {}, pressed = {.P})
	play_scene_update(&play_data, &game_data, engine_state)
	// Then the play scene pauses
	play := &play_data.(Play_Scene_Data)
	testing.expect_value(t, play.paused, true)

	// Given the pause panel has navigation focus and P is pressed again
	engine_state.ui.ctx.nav_active = true
	engine_state.ui.ctx.nav_id = 1
	engine.input_script_apply(&engine_state.input_manager, {}, pressed = {.P})

	// When the scene update runs
	play_scene_update(&play_data, &game_data, engine_state)

	// Then the unconsumed P press resumes the game
	testing.expect_value(t, play.paused, false)
}

@(test)
template_hidden_nav_focus_still_closes_settings_and_resumes_pause :: proc(t: ^testing.T) {
	// Given menu settings open with a remembered but hidden navigation focus
	menu_data: Game_Scene_Data = Menu_Scene_Data {
		show_settings = true,
	}
	game_data: Game_Data
	state := new(engine.Engine_State)
	defer free(state)
	state.ui.ctx.nav_id = 41
	state.ui.ctx.nav_active = false
	state.ui.ctx.nav_back_pressed = true

	// When the menu scene updates
	menu_scene_update(&menu_data, &game_data, state)

	// Then settings close and the game does not quit
	menu := &menu_data.(Menu_Scene_Data)
	testing.expect_value(t, menu.show_settings, false)
	testing.expect_value(t, game_data.quit_requested, false)

	// Given a paused play scene with a remembered but hidden navigation focus
	play_data: Game_Scene_Data = Play_Scene_Data {
		paused = true,
	}
	state.ui.ctx.nav_id = 42
	state.ui.ctx.nav_active = false
	state.ui.ctx.nav_back_pressed = true

	// When the play scene updates
	play_scene_update(&play_data, &game_data, state)

	// Then pause resumes and the game does not quit
	play := &play_data.(Play_Scene_Data)
	testing.expect_value(t, play.paused, false)
	testing.expect_value(t, game_data.quit_requested, false)
}
