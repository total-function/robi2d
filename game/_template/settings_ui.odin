package game

import "core:fmt"
import "robi2d:engine"

@(private)
settings_rebind_action: Maybe(Game_Action)
@(private)
settings_message: string

// settings_is_rebinding reports whether a rebind is waiting for input. The
// game loop uses it to keep the Quit action from firing.
settings_is_rebinding :: proc() -> bool {
	return settings_rebind_action != nil
}

// settings_update captures the next input while a rebind is active.
settings_update :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) {
	if settings_rebind_action == nil {
		return
	}
	action := settings_rebind_action.?
	binding, captured := engine.input_capture_binding(&engine_state.input_manager)
	if !captured {
		return
	}
	if keyboard_binding, ok := binding.(engine.Input_Keyboard_Binding);
	   ok && keyboard_binding.key == engine.Keyboard_Key.Escape {
		settings_rebind_action = nil
		settings_message = "Rebind cancelled."
		return
	}

	_, conflict := engine.input_action_has_conflict(&data.action_map, action, binding)
	if conflict {
		settings_message = "Conflict: that input is already bound."
		return
	}

	engine.input_clear_bindings(&data.action_map, action)
	engine.input_bind(&data.action_map, action, binding)
	settings_rebind_action = nil
	settings_message = "Binding changed. Press Save Settings to keep it."
}

// settings_ui_draw draws the settings panel. Call it from a menu or pause
// overlay.
settings_ui_draw :: proc(
	ctx: ^engine.UI_Context,
	data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	engine.ui_separator_text(ctx, "Settings")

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
	engine.ui_end_groupbox(ctx)

	engine.ui_begin_groupbox(ctx, "Bindings")
	for action in ([2]Game_Action{.Pause, .Quit}) {
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, _settings_binding_label(data, action)) {
			settings_rebind_action = action
			settings_message = "Press a key, mouse button, or gamepad button. Escape cancels."
		}
	}
	engine.ui_end_groupbox(ctx)

	if settings_rebind_action != nil {
		engine.ui_label(ctx, "Listening for input...")
	} else if len(settings_message) > 0 {
		engine.ui_label(ctx, settings_message)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Save Settings") {
		err := settings_save(data)
		if engine.save_error_ok(err) {
			settings_message = "Settings saved."
		} else {
			settings_message = "Could not save settings."
		}
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Reset Bindings") {
		engine.input_clear_bindings(&data.action_map, .Pause)
		engine.input_clear_bindings(&data.action_map, .Quit)
		game_action_bind_defaults(&data.action_map)
		settings_rebind_action = nil
		settings_message = "Bindings reset. Press Save Settings to keep it."
	}

	// Apply the edits after the widgets have changed the values.
	settings_apply(data, engine_state)
}

@(private)
_settings_binding_label :: proc(data: ^Game_Data, action: Game_Action) -> string {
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
