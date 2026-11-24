package game_test

import "../../engine"

// SETTINGS_APP_NAME is the directory under the save root that holds this
// game's files.
SETTINGS_APP_NAME :: "game_test"

// SETTINGS_FILE is the game-owned name for the demo settings. It holds the
// input bindings too, as engine-encoded lines.
SETTINGS_FILE :: "settings.json"

// SETTINGS_VERSION is the layout version written to settings.json. Bump it
// when a field changes meaning, and migrate older data on load.
SETTINGS_VERSION :: 1

// Game_Settings is the demo settings written through the engine save format.
// It holds only values the Settings window exposes.
Game_Settings :: struct {
	music_volume:  f32,
	sfx_volume:    f32,
	muted:         bool,
	ui_volume:     f32,
	show_hitboxes: bool,
	shadows:       bool,
	difficulty:    Difficulty,
	width:         int,
	height:        int,
	fullscreen:    bool,
	post_process:  bool,
	// bindings holds one "Action<TAB>binding" line per binding. The engine
	// encodes and decodes the lines, and the game owns the list.
	bindings:      []string,
}

// REPRO_FILE is the game-owned name for a shared state repro snapshot.
REPRO_FILE :: "repro.json"

// REPRO_VERSION is the layout version written to repro.json.
REPRO_VERSION :: 1

// Game_Repro_State holds the shared game state and active scene state needed
// to reload into the same scene for bug reproduction.
Game_Repro_State :: struct {
	scene_id:               Game_Scene_Id,
	camera_target:          engine.Vec2,
	camera_zoom:            f32,
	camera_rotation:        f32,
	camera_mode:            engine.Camera_Mode,
	settings:               Game_Settings,
	test_demo_angle:        f32,
	test_demo_target:       engine.Vec2,
	world_player_position:  engine.Vec2,
	world_editor_enabled:   bool,
	world_show_borders:     bool,
	world_paint_layer:      World_Layer,
	physics_show_solver:    bool,
	physics_self_collision: bool,
	physics_rigid_enabled:  bool,
}

@(private)
game_settings_message: string
@(private)
game_repro_message: string

// game_settings_collect copies the current demo values into a Game_Settings.
game_settings_collect :: proc(data: ^Game_Data) -> Game_Settings {
	return {
		music_volume = data.music_bus.volume,
		sfx_volume = data.sfx_bus.volume,
		muted = toggle_mute,
		ui_volume = f32(volume),
		show_hitboxes = toggle_hitboxes,
		shadows = toggle_shadows,
		difficulty = difficulty,
		width = engine.screen_get_width(),
		height = engine.screen_get_height(),
		fullscreen = toggle_fullscreen,
		post_process = data.post_process_enabled,
	}
}

// game_settings_apply copies settings into the buses, window mode, screen
// size, and the UI globals. Call it after the engine services exist.
game_settings_apply :: proc(
	settings: Game_Settings,
	data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {

	engine.audio_bus_set_volume(&data.music_bus, settings.music_volume)
	engine.audio_bus_set_volume(&data.sfx_bus, settings.sfx_volume)
	toggle_mute = settings.muted
	volume = engine.UI_Real(clamp(settings.ui_volume, 0, 1))
	toggle_hitboxes = settings.show_hitboxes
	toggle_shadows = settings.shadows
	difficulty = _game_settings_valid_difficulty(settings.difficulty)
	data.post_process_enabled = settings.post_process

	toggle_fullscreen = settings.fullscreen
	prev_toggle_fullscreen = settings.fullscreen
	if settings.fullscreen {
		engine.window_set_mode(&engine_state.window, .Borderless_Fullscreen)
	} else {
		engine.window_set_mode(&engine_state.window, GAME_DEFAULT_WINDOW_MODE)
	}

	if settings.width > 0 && settings.height > 0 {
		engine.screen_set_size(settings.width, settings.height)
		engine_state.camera.offset = engine.screen_get_physical_size() / 2
		dropdown_selected_resolution_index = _game_settings_resolution_index(
			settings.width,
			settings.height,
		)
		dropdown_previous_selected_resolution_index = dropdown_selected_resolution_index
	}

	engine_state.ui.ctx.style.shadow_offset = settings.shadows ? 3 : 0
	engine_state.ui.ctx.style.text_shadow_offset = settings.shadows ? 1 : 0
}

// game_settings_save writes the current demo values to SETTINGS_FILE. The
// engine owns the encoding; the game owns the path and the data.
game_settings_save :: proc(data: ^Game_Data) -> engine.Save_Error {
	settings := game_settings_collect(data)
	bindings, encoded := engine.input_map_encode(data.action_map, game_action_name)
	if !encoded {
		return engine.Save_Error{kind = .Invalid_Data}
	}
	defer engine.input_map_lines_destroy(&bindings)
	settings.bindings = bindings

	path, path_error := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, settings, SETTINGS_VERSION)
}

// game_settings_load reads SETTINGS_FILE and applies it, including the input
// bindings. A missing file is a normal first run: it returns false without
// logging. Older data loads, and a newer version is rejected with a warning.
game_settings_load :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) -> bool {
	path, path_error := engine.save_path(SETTINGS_APP_NAME, SETTINGS_FILE)
	if !engine.save_error_ok(path_error) {
		message_buf: [256]u8
		engine.logger_warnf("settings: %s", engine.save_error_format(path_error, message_buf[:]))
		return false
	}

	settings: Game_Settings
	_, err := engine.save_read_file(path, &settings, SETTINGS_VERSION)
	if !engine.save_error_ok(err) {
		if err.kind != .Not_Found {
			message_buf: [256]u8
			engine.logger_warnf("settings: %s", engine.save_error_format(err, message_buf[:]))
		}
		return false
	}
	defer engine.input_map_lines_destroy(&settings.bindings)

	if len(settings.bindings) > 0 {
		if !engine.input_map_decode(settings.bindings, &data.action_map, game_action_from_name) {
			engine.logger_warnf("settings: no input bindings loaded")
		}
	}
	game_settings_apply(settings, data, engine_state)
	return true
}

// game_settings_draw shows the Save Settings button and its status message.
// It sits below the Save, Load, and Reset Bindings controls.
game_settings_draw :: proc(ctx: ^engine.UI_Context, data: ^Game_Data) {
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Settings") {
		err := game_settings_save(data)
		if engine.save_error_ok(err) {
			game_settings_message = "Settings saved."
		} else {
			game_settings_message = "Could not save settings."
		}
	}
	if len(game_settings_message) > 0 {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, game_settings_message)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Repro State") {
		err := game_repro_save(data, &engine_state)
		if engine.save_error_ok(err) {
			game_repro_message = "Repro state saved."
		} else {
			game_repro_message = "Could not save repro state."
		}
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Load Repro State") {
		if game_repro_load(data, &engine_state) {
			game_repro_message = "Repro state loaded."
		} else {
			game_repro_message = "Could not load repro state."
		}
	}
	if len(game_repro_message) > 0 {
		engine.ui_layout_row(ctx, {-1})
		engine.ui_label(ctx, game_repro_message)
	}
}

// game_repro_collect snapshots the shared game state, camera, and active scene
// fields into a serializable Game_Repro_State.
game_repro_collect :: proc(data: ^Game_Data, state: ^engine.Engine_State) -> Game_Repro_State {
	scene_id := Game_Scene_Id.Start
	if active_id, found := data.scene_manager.current_scene_id.?; found {
		scene_id = active_id
	}
	repro := Game_Repro_State {
		scene_id              = scene_id,
		camera_target         = state.camera.target,
		camera_zoom           = state.camera.zoom,
		camera_rotation       = state.camera.rotation,
		camera_mode           = state.camera.mode,
		settings              = game_settings_collect(data),
		test_demo_target      = camera_demo_target,
		world_show_borders    = true,
		physics_rigid_enabled = true,
	}
	if current := data.scene_manager.current_scene; current != nil {
		switch &scene in current.scene_data {
		case Start_Scene_Data, End_Scene_Data:
		case Test_Scene_Data:
			repro.test_demo_angle = scene.camera_demo_angle
		case World_Scene_Data:
			repro.world_player_position = scene.player.position
			repro.world_editor_enabled = scene.editor_enabled
			repro.world_show_borders = scene.show_chunk_borders
			repro.world_paint_layer = scene.paint_layer
		case Physics_Scene_Data:
			repro.physics_show_solver = scene.show_solver
			repro.physics_self_collision = scene.solver.soft_self_collision
			repro.physics_rigid_enabled = scene.solver.rigid_enabled
		}
	}
	return repro
}

// game_repro_apply restores a Game_Repro_State into the shared game state,
// switches to the saved scene when scenes are registered, and applies the
// saved scene and camera fields.
game_repro_apply :: proc(repro: Game_Repro_State, data: ^Game_Data, state: ^engine.Engine_State) {
	game_settings_apply(repro.settings, data, state)
	if _, registered := data.scene_manager.scene_map[repro.scene_id]; registered {
		data.scene_transition_phase = .None
		engine.scene_manager_switch_scene_instant(&data.scene_manager, repro.scene_id, state)
	}
	state.camera.target = repro.camera_target
	if repro.camera_zoom > 0 {
		state.camera.zoom = repro.camera_zoom
	}
	state.camera.rotation = repro.camera_rotation
	state.camera.mode = repro.camera_mode
	camera_demo_target = repro.test_demo_target

	if current := data.scene_manager.current_scene; current != nil {
		switch &scene in current.scene_data {
		case Start_Scene_Data, End_Scene_Data:
		case Test_Scene_Data:
			scene.camera_demo_angle = repro.test_demo_angle
		case World_Scene_Data:
			scene.player.position = repro.world_player_position
			scene.editor_enabled = repro.world_editor_enabled
			scene.show_chunk_borders = repro.world_show_borders
			scene.paint_layer = repro.world_paint_layer
			scene.camera_initialized = true
		case Physics_Scene_Data:
			scene.show_solver = repro.physics_show_solver
			scene.solver.soft_self_collision = repro.physics_self_collision
			scene.solver.rigid_enabled = repro.physics_rigid_enabled
			scene.camera_initialized = true
		}
	}
}

// game_repro_save writes the shared game and scene state to REPRO_FILE.
@(require_results)
game_repro_save :: proc(data: ^Game_Data, state: ^engine.Engine_State) -> engine.Save_Error {
	repro := game_repro_collect(data, state)
	bindings, encoded := engine.input_map_encode(data.action_map, game_action_name)
	if !encoded {
		return engine.Save_Error{kind = .Invalid_Data}
	}
	defer engine.input_map_lines_destroy(&bindings)
	repro.settings.bindings = bindings

	path, path_error := engine.save_path(SETTINGS_APP_NAME, REPRO_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, repro, REPRO_VERSION)
}

// game_repro_load reads REPRO_FILE and restores the saved scene, camera, and
// shared game state.
game_repro_load :: proc(data: ^Game_Data, state: ^engine.Engine_State) -> bool {
	path, path_error := engine.save_path(SETTINGS_APP_NAME, REPRO_FILE)
	if !engine.save_error_ok(path_error) {
		return false
	}

	repro: Game_Repro_State
	_, err := engine.save_read_file(path, &repro, REPRO_VERSION)
	if !engine.save_error_ok(err) {
		return false
	}
	defer engine.input_map_lines_destroy(&repro.settings.bindings)

	if len(repro.settings.bindings) > 0 {
		_ = engine.input_map_decode(
			repro.settings.bindings,
			&data.action_map,
			game_action_from_name,
		)
	}
	game_repro_apply(repro, data, state)
	return true
}

@(private)
_game_settings_valid_difficulty :: proc(value: Difficulty) -> Difficulty {
	switch value {
	case .Easy, .Normal, .Hard:
		return value
	}
	return .Normal
}

@(private)
_game_settings_resolution_index :: proc(width, height: int) -> int {
	for resolution, index in dropdown_resolutions {
		if resolution.w == width && resolution.h == height {
			return index
		}
	}
	return -1
}
