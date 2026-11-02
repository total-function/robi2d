package game_test

import "../../engine"
import "core:fmt"
import "core:os"
import "core:reflect"
import "core:strings"

INPUT_BINDINGS_FILE :: "input_bindings.txt"

@(private)
input_settings_rebind_action: Maybe(Game_Action)
@(private)
input_settings_message: string

input_settings_is_rebinding :: proc() -> bool {
	return input_settings_rebind_action != nil
}

input_settings_update :: proc(engine_state: ^engine.Engine_State) {
	data := game_data_from_state(engine_state)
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
	input_settings_message = "Binding changed. Press Save Bindings to keep it."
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
	if .SUBMIT in engine.ui_button(ctx, "Save Bindings") {
		if input_settings_save(data) {
			input_settings_message = "Bindings saved."
		} else {
			input_settings_message = "Could not save bindings."
		}
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Load Bindings") {
		if input_settings_load(data) {
			input_settings_message = "Bindings loaded."
		} else {
			input_settings_message = "No saved bindings found."
		}
	}
	engine.ui_layout_row(ctx, {-1})
	if .SUBMIT in engine.ui_button(ctx, "Reset Bindings") {
		input_settings_reset_defaults(data)
	}
}

input_settings_save :: proc(data: ^Game_Data) -> bool {
	builder := strings.builder_make(context.temp_allocator)
	defer strings.builder_destroy(&builder)
	for entry in data.action_map.actions {
		action_name, action_ok := reflect.enum_name_from_value(entry.action)
		if !action_ok {
			continue
		}
		for binding in entry.bindings {
			text, encoded := engine.input_binding_to_string(binding, context.temp_allocator)
			if !encoded {
				continue
			}
			fmt.sbprintf(&builder, "%s %s\n", action_name, text)
		}
	}
	return os.write_entire_file(INPUT_BINDINGS_FILE, strings.to_string(builder)) == nil
}

input_settings_load :: proc(data: ^Game_Data) -> bool {
	contents, read_error := os.read_entire_file(INPUT_BINDINGS_FILE, context.temp_allocator)
	if read_error != nil {
		return false
	}

	contents_text := string(contents)
	seen_actions: bit_set[Game_Action]
	loaded := false
	for raw_line in strings.split_iterator(&contents_text, "\n") {
		line := strings.trim_space(raw_line)
		if len(line) == 0 {
			continue
		}
		separator := strings.index(line, " ")
		if separator < 0 {
			continue
		}
		action_text := line[:separator]
		binding_text := strings.trim_space(line[separator + 1:])
		action, action_ok := reflect.enum_from_name(Game_Action, action_text)
		if !action_ok {
			engine.logger_warnf("input settings: unknown action '%s'", action_text)
			continue
		}
		binding, binding_ok := engine.input_binding_from_string(binding_text)
		if !binding_ok {
			engine.logger_warnf("input settings: invalid binding '%s'", binding_text)
			continue
		}
		if action not_in seen_actions {
			engine.input_clear_bindings(&data.action_map, action)
			seen_actions += {action}
		}
		engine.input_bind(&data.action_map, action, binding)
		loaded = true
	}
	return loaded
}

input_settings_reset_defaults :: proc(data: ^Game_Data) {
	engine.input_clear_bindings(&data.action_map, .Fire)
	engine.input_clear_bindings(&data.action_map, .Quit)
	game_action_bind_defaults(&data.action_map)
	input_settings_rebind_action = nil
	input_settings_message = "Bindings reset to defaults."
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
