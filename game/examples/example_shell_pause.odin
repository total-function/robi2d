package game

import "../../engine"
import "core:fmt"

@(private)
example_shell_rebind_action: Maybe(Example_Action)
@(private)
example_shell_message: string
@(private)
_example_shell_pause_root: ^engine.UI_Container

// example_shell_update_input reads the shell keys: pause, debug, and an active
// rebind capture. It runs after the UI frame, so a focused UI panel can grab or
// consume input first.
example_shell_update_input :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	if example_shell_rebind_action != nil {
		example_shell_capture_rebind(data, engine_state)
		return
	}

	if engine.input_action_went_down(
		data.action_map,
		&engine_state.input_manager,
		.Global,
		.Debug,
	) {
		data.show_debug = !data.show_debug
		data.settings.show_debug = data.show_debug
	}

	if data.show_settings {
		return
	}
	ctx := &engine_state.ui.ctx
	if ctx.modal_active {
		return
	}
	if !engine.input_action_went_down(
		data.action_map,
		&engine_state.input_manager,
		.Global,
		.Pause,
	) {
		return
	}
	current, has_scene := data.scene_manager.current_scene_id.?
	if !has_scene || !example_is_game_scene(current) {
		return
	}
	// A scene result menu owns its own navigation focus. Do not open the shell
	// pause panel over it. The pause panel itself is the only allowed focus.
	focused_root := _example_shell_focused_root(ctx)
	if focused_root != nil && focused_root != _example_shell_pause_root {
		return
	}
	data.paused = !data.paused
	data.show_settings = false
}

// example_shell_handle_back closes the shell settings panel or resumes the
// shell pause panel on a UI back press. Back presses that belong to a scene
// result modal or menu leave the shell pause state alone.
example_shell_handle_back :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx
	if !engine.ui_nav_back_pressed(ctx) {
		return
	}
	if data.show_settings || example_shell_rebind_action != nil {
		data.show_settings = false
		example_shell_rebind_action = nil
		example_shell_message = ""
		return
	}
	if ctx.modal_active {
		return
	}
	if data.paused && _example_shell_focused_root(ctx) == _example_shell_pause_root {
		data.paused = false
	}
}

@(private)
_example_shell_focused_root :: proc(ctx: ^engine.UI_Context) -> ^engine.UI_Container {
	if ctx.nav_id == 0 {
		return nil
	}
	for index in 0 ..< int(ctx.nav_item_count) {
		if ctx.nav_items[index].id == ctx.nav_id {
			return ctx.nav_items[index].root
		}
	}
	for index in 0 ..< int(ctx.nav_previous_count) {
		if ctx.nav_previous_items[index].id == ctx.nav_id {
			return ctx.nav_previous_items[index].root
		}
	}
	return nil
}

// example_shell_capture_rebind stores the next input as the binding for the
// action being edited. Escape cancels.
@(private)
example_shell_capture_rebind :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	action := example_shell_rebind_action.?
	binding, captured := engine.input_capture_binding(&engine_state.input_manager)
	if !captured {
		return
	}
	if keyboard_binding, ok := binding.(engine.Input_Keyboard_Binding);
	   ok && keyboard_binding.key == engine.Keyboard_Key.Escape {
		example_shell_rebind_action = nil
		example_shell_message = "Rebind cancelled."
		return
	}

	_, conflict := engine.input_action_has_conflict(&data.action_map, action, binding)
	if conflict {
		example_shell_message = "Conflict: that input is already bound."
		return
	}

	engine.input_clear_bindings(&data.action_map, action)
	engine.input_bind(&data.action_map, action, binding)
	example_shell_rebind_action = nil
	example_shell_message = "Binding changed. Press Save Settings to keep it."
}

// example_shell_draw draws the shared overlays after the scene: the debug
// stats, the pause panel on a game scene, and the settings panel when open.
example_shell_draw :: proc(data: ^Example_Data, engine_state: ^engine.Engine_State) {
	ctx := &engine_state.ui.ctx

	if data.show_debug {
		example_shell_debug_draw(ctx, data)
	}

	current, has_scene := data.scene_manager.current_scene_id.?
	if has_scene && example_is_game_scene(current) && data.paused {
		example_shell_pause_draw(ctx, data)
	} else {
		_example_shell_pause_root = nil
	}

	if data.show_settings {
		example_shell_settings_draw(ctx, data, engine_state)
	}
}

// example_shell_pause_draw draws the pause panel on top of a game scene.
@(private)
example_shell_pause_draw :: proc(ctx: ^engine.UI_Context, data: ^Example_Data) {
	pause_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{360, 230},
		.Middle_Center,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Paused", pause_rect, {.RESPONSIVE}) {
		_example_shell_pause_root = ctx.container_stack.items[ctx.container_stack.idx - 1]
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Resume", options = {.ALIGN_CENTER, .DEFAULT_FOCUS}) {
			example_play_sfx(data, data.assets.click, 0.5)
			data.paused = false
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Settings") {
			example_play_sfx(data, data.assets.click, 0.5)
			data.show_settings = true
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Launcher") {
			example_play_sfx(data, data.assets.click, 0.5)
			data.paused = false
			example_shell_transition_start(data, .Launcher)
		}
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, "Quit") {
			example_play_sfx(data, data.assets.click, 0.5)
			data.quit_requested = true
		}
	}
}

// example_shell_settings_draw draws the shared settings panel. Call it while
// the panel is open.
example_shell_settings_draw :: proc(
	ctx: ^engine.UI_Context,
	data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	settings_rect := engine.ui_anchor_rect(
		engine.ui_screen_size(),
		{460, 440},
		.Top_Right,
		EXAMPLE_PANEL_MARGIN,
	)
	if engine.ui_hud_window(ctx, "Settings", settings_rect, {.RESPONSIVE}) {
		example_shell_settings_body(ctx, data, engine_state)
	}
}

@(private)
example_shell_settings_body :: proc(
	ctx: ^engine.UI_Context,
	data: ^Example_Data,
	engine_state: ^engine.Engine_State,
) {
	engine.ui_layout_row(ctx, {48, -1}, 48)
	if data.assets.has_atlas {
		if badge, found := engine.texture_atlas_get_tile(data.assets.atlas, "badge"); found {
			engine.ui_image(ctx, data.assets.atlas.texture, badge.source)
		} else {
			engine.ui_dummy(ctx, 48, 48)
		}
	} else {
		engine.ui_dummy(ctx, 48, 48)
	}
	engine.ui_label(ctx, "Settings")
	engine.ui_separator(ctx)

	engine.ui_begin_groupbox(ctx, "Audio")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Mute", &data.settings.muted, {.ALIGN_CENTER, .DEFAULT_FOCUS})
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "Music")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_slider(ctx, &data.settings.music_volume, 0, 1)
	engine.ui_layout_row(ctx, {-1})
	engine.ui_label(ctx, "Sound effects")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_slider(ctx, &data.settings.sfx_volume, 0, 1)
	engine.ui_end_groupbox(ctx)

	engine.ui_begin_groupbox(ctx, "Window")
	engine.ui_layout_row(ctx, {-1})
	engine.ui_toggle(ctx, "Fullscreen", &data.settings.fullscreen)
	engine.ui_layout_row(ctx, {-1})
	if .CHANGE in engine.ui_toggle(ctx, "Debug overlay", &data.settings.show_debug) {
		data.show_debug = data.settings.show_debug
	}
	engine.ui_end_groupbox(ctx)

	engine.ui_begin_groupbox(ctx, "Bindings")
	for action in ([2]Example_Action{.Pause, .Debug}) {
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, _example_binding_label(data, action)) {
			example_shell_rebind_action = action
			example_shell_message = "Press a key, mouse button, or gamepad button. Escape cancels."
		}
	}
	engine.ui_end_groupbox(ctx)

	if example_shell_rebind_action != nil {
		engine.ui_label(ctx, "Listening for input...")
	} else if len(example_shell_message) > 0 {
		engine.ui_label(ctx, example_shell_message)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Settings") {
		if engine.save_error_ok(example_settings_save(data)) {
			example_shell_message = "Settings saved."
			engine.ui_toast(ctx, "Settings saved.", .CHECK, 150)
		} else {
			example_shell_message = "Could not save settings."
			engine.ui_toast(ctx, "Settings save failed.", .CLOSE, 180)
		}
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Reset Bindings") {
		engine.input_clear_bindings(&data.action_map, .Pause)
		engine.input_clear_bindings(&data.action_map, .Debug)
		example_action_bind_defaults(&data.action_map)
		example_shell_rebind_action = nil
		example_shell_message = "Bindings reset. Press Save Settings to keep it."
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Close") {
		data.show_settings = false
		example_shell_rebind_action = nil
	}

	example_settings_apply(data, engine_state)
}

@(private)
_example_binding_label :: proc(data: ^Example_Data, action: Example_Action) -> string {
	bindings := engine.input_get_bindings(data.action_map, action)
	if len(bindings) == 0 {
		return fmt.tprintf("%v: Unbound", action)
	}
	text, encoded := engine.input_binding_to_string(bindings[0], context.temp_allocator)
	if !encoded {
		return fmt.tprintf("%v: ?", action)
	}
	if len(bindings) > 1 {
		return fmt.tprintf("%v: %s +%d", action, text, len(bindings) - 1)
	}
	return fmt.tprintf("%v: %s", action, text)
}
