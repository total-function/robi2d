package game_test

import "../../engine"
import "core:fmt"
import "core:reflect"

@(private)
input_settings_rebind_action: Maybe(Game_Action)
@(private)
input_settings_message: string

// game_action_name returns the stable name used in the settings file.
game_action_name :: proc(action: Game_Action) -> (string, bool) {
	return reflect.enum_name_from_value(action)
}

// game_action_from_name resolves a name written by game_action_name.
game_action_from_name :: proc(name: string) -> (Game_Action, bool) {
	return reflect.enum_from_name(Game_Action, name)
}

input_settings_is_rebinding :: proc() -> bool {
	return input_settings_rebind_action != nil
}

input_settings_update :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) {
	if input_settings_rebind_action == nil {
		return
	}
	action := input_settings_rebind_action.?
	binding, captured := engine.input_capture_binding(&engine_state.input_manager)
	if !captured {
		return
	}
	if keyboard_binding, ok := binding.(engine.Input_Keyboard_Binding);
	   ok && keyboard_binding.key == engine.Keyboard_Key.Escape {
		input_settings_rebind_action = nil
		input_settings_message = "Rebind cancelled."
		return
	}

	_, conflict := engine.input_action_has_conflict(&data.action_map, action, binding)
	if conflict {
		input_settings_message = "Conflict: that input is already bound."
		return
	}

	engine.input_clear_bindings(&data.action_map, action)
	engine.input_bind(&data.action_map, action, binding)
	input_settings_rebind_action = nil
	input_settings_message = "Binding changed. Press Save Settings to keep it."
}

input_settings_draw :: proc(ctx: ^engine.UI_Context, data: ^Game_Data) {
	engine.ui_separator_text(ctx, "Controls")
	engine.ui_begin_groupbox(ctx, "Bindings")
	for action in ([2]Game_Action{.Fire, .Quit}) {
		engine.ui_layout_row(ctx, {-1})
		if .SUBMIT in engine.ui_button(ctx, _input_settings_binding_label(data, action)) {
			input_settings_rebind_action = action
			input_settings_message = "Press a key, mouse button, or gamepad button. Escape cancels."
		}
	}
	engine.ui_end_groupbox(ctx)

	if input_settings_rebind_action != nil {
		engine.ui_label(ctx, "Listening for input...")
	} else if len(input_settings_message) > 0 {
		engine.ui_label(ctx, input_settings_message)
	}

	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Reset Bindings") {
		input_settings_reset_defaults(data)
	}
}

input_settings_reset_defaults :: proc(data: ^Game_Data) {
	engine.input_clear_bindings(&data.action_map, .Fire)
	engine.input_clear_bindings(&data.action_map, .Quit)
	game_action_bind_defaults(&data.action_map)
	input_settings_rebind_action = nil
	input_settings_message = "Bindings reset. Press Save Settings to keep it."
}

@(private)
_input_settings_binding_label :: proc(data: ^Game_Data, action: Game_Action) -> string {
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
