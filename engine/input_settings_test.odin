#+build !js
package engine

import "core:reflect"
import "core:testing"

@(private)
_input_settings_test_name :: proc(action: Test_Bind_Action) -> (string, bool) {
	return reflect.enum_name_from_value(action)
}

@(private)
_input_settings_test_from_name :: proc(name: string) -> (Test_Bind_Action, bool) {
	return reflect.enum_from_name(Test_Bind_Action, name)
}

@(test)
input_map_round_trips_through_lines :: proc(t: ^testing.T) {
	// Given a map with a keyboard and a mouse binding
	source: Input_Action_Map(Test_Bind_Action)
	input_map_init(&source)
	defer input_map_destroy(&source)
	input_bind(&source, .Jump, input_keyboard_binding(.Space))
	input_bind(&source, .Fire, input_mouse_binding(.Left))

	// When it is encoded and decoded into a new map
	lines, encoded := input_map_encode(source, _input_settings_test_name)
	defer input_map_lines_destroy(&lines)
	testing.expect(t, encoded, "encode failed")

	target: Input_Action_Map(Test_Bind_Action)
	input_map_init(&target)
	defer input_map_destroy(&target)
	loaded := input_map_decode(lines, &target, _input_settings_test_from_name)

	// Then every binding is present again
	testing.expect(t, loaded, "decode failed")
	testing.expect_value(t, len(input_get_bindings(target, .Jump)), 1)
	testing.expect_value(t, len(input_get_bindings(target, .Fire)), 1)
	testing.expect_value(t, input_get_bindings(target, .Jump)[0], input_keyboard_binding(.Space))
	testing.expect_value(t, input_get_bindings(target, .Fire)[0], input_mouse_binding(.Left))
}

@(test)
input_map_decode_skips_unknown_actions :: proc(t: ^testing.T) {
	// Given a line with an unknown action and one valid line
	lines := []string{"Missing\tkeyboard:Space", "Jump\tkeyboard:Enter"}

	// When
	target: Input_Action_Map(Test_Bind_Action)
	input_map_init(&target)
	defer input_map_destroy(&target)
	loaded := input_map_decode(lines, &target, _input_settings_test_from_name)

	// Then only the valid line loads
	testing.expect(t, loaded, "expected the valid line to load")
	testing.expect_value(t, len(input_get_bindings(target, .Jump)), 1)
	testing.expect_value(t, input_get_bindings(target, .Jump)[0], input_keyboard_binding(.Enter))
}

@(test)
input_map_decode_keeps_actions_that_are_not_saved :: proc(t: ^testing.T) {
	// Given a map with a default binding for an action the file omits
	target: Input_Action_Map(Test_Bind_Action)
	input_map_init(&target)
	defer input_map_destroy(&target)
	input_bind(&target, .Move, input_keyboard_binding(.W))

	// When a file names only Jump
	lines := []string{"Jump\tkeyboard:Enter"}
	loaded := input_map_decode(lines, &target, _input_settings_test_from_name)

	// Then Move keeps its default binding
	testing.expect(t, loaded, "expected the saved line to load")
	testing.expect_value(t, len(input_get_bindings(target, .Move)), 1)
	testing.expect_value(t, input_get_bindings(target, .Move)[0], input_keyboard_binding(.W))
}
