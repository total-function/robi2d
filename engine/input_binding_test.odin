#+build !js
package engine

import "core:testing"

Test_Bind_Action :: enum {
	Jump,
	Fire,
	Move,
}

@(private)
_input_binding_test_capture_options :: proc() -> Input_Capture_Options {
	return {deadzone = GAMEPAD_DEFAULT_DEADZONE, capture_gamepad_axes = false}
}

@(test)
input_bindings_conflict_detects_a_compatible_key :: proc(t: ^testing.T) {
	// Given
	binding_a := input_keyboard_binding(.Space)
	binding_b := input_keyboard_binding(.Space, {.Control})

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, true)
}

@(test)
input_bindings_conflict_allows_different_modifiers :: proc(t: ^testing.T) {
	// Given
	binding_a := input_keyboard_binding(.Space, {.Control})
	binding_b := input_keyboard_binding(.Space, {.Shift})

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_bindings_conflict_allows_different_keys :: proc(t: ^testing.T) {
	// Given
	binding_a := input_keyboard_binding(.Space)
	binding_b := input_keyboard_binding(.Enter)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_bindings_conflict_detects_a_mouse_button :: proc(t: ^testing.T) {
	// Given
	binding_a := input_mouse_binding(.Left)
	binding_b := input_mouse_binding(.Left)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, true)
}

@(test)
input_bindings_conflict_allows_different_kinds :: proc(t: ^testing.T) {
	// Given
	binding_a := input_keyboard_binding(.Space)
	binding_b := input_mouse_binding(.Left)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_bindings_conflict_detects_a_gamepad_button :: proc(t: ^testing.T) {
	// Given
	binding_a := input_gamepad_button_binding(0, .Right_Face_Down)
	binding_b := input_gamepad_button_binding(0, .Right_Face_Down)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, true)
}

@(test)
input_bindings_conflict_checks_the_gamepad_index :: proc(t: ^testing.T) {
	// Given
	binding_a := input_gamepad_button_binding(0, .Right_Face_Down)
	binding_b := input_gamepad_button_binding(1, .Right_Face_Down)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_bindings_conflict_checks_the_axis_direction :: proc(t: ^testing.T) {
	// Given
	binding_a := input_gamepad_axis_binding(0, .Left_Stick_X, -1)
	binding_b := input_gamepad_axis_binding(0, .Left_Stick_X, 1)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_chord_binding_rejects_zero_keys :: proc(t: ^testing.T) {
	// When
	_, ok := input_chord_binding(nil)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_chord_binding_rejects_more_keys_than_the_cap :: proc(t: ^testing.T) {
	// Given one key more than the cap
	keys := []Keyboard_Key{.A, .B, .C, .D, .E}

	// When
	_, ok := input_chord_binding(keys)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_chord_binding_accepts_the_cap :: proc(t: ^testing.T) {
	// Given exactly the cap
	keys := []Keyboard_Key{.A, .B, .C, .D}

	// When
	binding, ok := input_chord_binding(keys)

	// Then
	testing.expect_value(t, ok, true)
	chord, chord_ok := binding.(Input_Chord_Binding)
	testing.expect_value(t, chord_ok, true)
	testing.expect_value(t, chord.key_count, INPUT_CHORD_MAX_KEYS)
}

@(test)
input_bindings_conflict_detects_a_reordered_chord :: proc(t: ^testing.T) {
	// Given two chords with the same keys in a different order
	binding_a, a_ok := input_chord_binding([]Keyboard_Key{.Left_Control, .Left_Shift, .S})
	binding_b, b_ok := input_chord_binding([]Keyboard_Key{.S, .Left_Control, .Left_Shift})
	testing.expect_value(t, a_ok, true)
	testing.expect_value(t, b_ok, true)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, true)
}

@(test)
input_bindings_conflict_allows_different_chords :: proc(t: ^testing.T) {
	// Given two chords that share one key
	binding_a, a_ok := input_chord_binding([]Keyboard_Key{.Left_Control, .S})
	binding_b, b_ok := input_chord_binding([]Keyboard_Key{.Left_Control, .D})
	testing.expect_value(t, a_ok, true)
	testing.expect_value(t, b_ok, true)

	// When
	conflict := input_bindings_conflict(binding_a, binding_b)

	// Then
	testing.expect_value(t, conflict, false)
}

@(test)
input_bindings_conflict_allows_a_chord_and_a_key :: proc(t: ^testing.T) {
	// Given a chord and a single key binding
	chord, chord_ok := input_chord_binding([]Keyboard_Key{.Left_Control, .S})
	key := input_keyboard_binding(.S)
	testing.expect_value(t, chord_ok, true)

	// When
	conflict := input_bindings_conflict(chord, key)

	// Then different binding kinds never conflict
	testing.expect_value(t, conflict, false)
}

@(test)
input_action_has_conflict_finds_another_action :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Bind_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)
	input_bind(&input_action_map, .Jump, input_keyboard_binding(.Space))

	// When
	other_action, found := input_action_has_conflict(
		&input_action_map,
		.Fire,
		input_keyboard_binding(.Space),
	)

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, other_action, Test_Bind_Action.Jump)
}

@(test)
input_action_has_conflict_ignores_the_same_action :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Bind_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)
	input_bind(&input_action_map, .Jump, input_keyboard_binding(.Space))

	// When
	_, found := input_action_has_conflict(&input_action_map, .Jump, input_keyboard_binding(.Space))

	// Then
	testing.expect_value(t, found, false)
}

@(test)
input_capture_binding_takes_a_key_down :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{Event_Key_Went_Down{key = .Space}})

	// When
	binding, captured := input_capture_binding(
		&input_manager,
		_input_binding_test_capture_options(),
	)

	// Then
	testing.expect_value(t, captured, true)
	keyboard_binding, ok := binding.(Input_Keyboard_Binding)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, keyboard_binding.key, Keyboard_Key.Space)
	testing.expect_value(t, input_has_peripheral_event_to_process(input_manager, .Keyboard), false)
}

@(test)
input_capture_binding_skips_a_modifier_key :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{Event_Key_Went_Down{key = .Left_Control}})

	// When
	_, captured := input_capture_binding(&input_manager, _input_binding_test_capture_options())

	// Then
	testing.expect_value(t, captured, false)
}

@(test)
input_capture_binding_takes_a_key_after_a_modifier :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(
		&input_manager,
		[]Event{Event_Key_Went_Down{key = .Left_Control}, Event_Key_Went_Down{key = .Space}},
	)

	// When
	binding, captured := input_capture_binding(
		&input_manager,
		_input_binding_test_capture_options(),
	)

	// Then
	testing.expect_value(t, captured, true)
	keyboard_binding, ok := binding.(Input_Keyboard_Binding)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, keyboard_binding.key, Keyboard_Key.Space)
}

@(test)
input_capture_binding_takes_a_mouse_button :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{Event_Mouse_Button_Went_Down{button = .Left}})

	// When
	binding, captured := input_capture_binding(
		&input_manager,
		_input_binding_test_capture_options(),
	)

	// Then
	testing.expect_value(t, captured, true)
	mouse_binding, ok := binding.(Input_Mouse_Binding)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, mouse_binding.button, Mouse_Button.Left)
}

@(test)
input_capture_binding_takes_a_gamepad_button :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(
		&input_manager,
		[]Event{Event_Gamepad_Button_Went_Down{gamepad = 0, button = .Right_Face_Down}},
	)

	// When
	binding, captured := input_capture_binding(
		&input_manager,
		_input_binding_test_capture_options(),
	)

	// Then
	testing.expect_value(t, captured, true)
	gamepad_binding, ok := binding.(Input_Gamepad_Button_Binding)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, gamepad_binding.button, Gamepad_Button.Right_Face_Down)
}

@(test)
input_capture_binding_returns_empty_without_events :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{})

	// When
	_, captured := input_capture_binding(&input_manager, _input_binding_test_capture_options())

	// Then
	testing.expect_value(t, captured, false)
}

@(test)
input_binding_round_trips_a_keyboard_binding_without_modifiers :: proc(t: ^testing.T) {
	// Given
	binding := input_keyboard_binding(.Space)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "keyboard:Space")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_keyboard_binding :: proc(t: ^testing.T) {
	// Given
	binding := input_keyboard_binding(.Space, {.Control, .Shift})

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "keyboard:Space+Control+Shift")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_mouse_binding :: proc(t: ^testing.T) {
	// Given
	binding := input_mouse_binding(.Right)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "mouse:Right")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_gamepad_button_binding :: proc(t: ^testing.T) {
	// Given
	binding := input_gamepad_button_binding(1, .Right_Face_Down)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "gamepad_button:1:Right_Face_Down")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_gamepad_axis_binding :: proc(t: ^testing.T) {
	// Given
	binding := input_gamepad_axis_binding(0, .Left_Stick_X, -1)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "gamepad_axis:0:Left_Stick_X:-1")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_chord_binding :: proc(t: ^testing.T) {
	// Given
	binding, binding_ok := input_chord_binding([]Keyboard_Key{.Left_Control, .S})
	testing.expect_value(t, binding_ok, true)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then the key order survives
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "chord:Left_Control+S")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_from_string_rejects_an_empty_chord :: proc(t: ^testing.T) {
	// Given
	text := "chord:"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_from_string_rejects_an_unknown_chord_key :: proc(t: ^testing.T) {
	// Given
	text := "chord:Left_Control+NotAKey"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_from_string_rejects_an_over_cap_chord :: proc(t: ^testing.T) {
	// Given one key more than the cap
	text := "chord:A+B+C+D+E"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_from_string_rejects_unknown_text :: proc(t: ^testing.T) {
	// Given
	text := "joystick:Fire"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_from_string_rejects_an_unknown_key :: proc(t: ^testing.T) {
	// Given
	text := "keyboard:NotAKey"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_from_string_rejects_a_zero_axis_direction :: proc(t: ^testing.T) {
	// Given
	text := "gamepad_axis:0:Left_Stick_X:0"

	// When
	_, ok := input_binding_from_string(text)

	// Then
	testing.expect_value(t, ok, false)
}

@(test)
input_binding_round_trips_a_keyboard_direction :: proc(t: ^testing.T) {
	// Given a reversed keyboard binding
	binding := input_keyboard_binding(.A, {.Control}, direction = -1)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then the direction survives
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "keyboard:A+Control:-1")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_round_trips_a_mouse_modifier_and_direction :: proc(t: ^testing.T) {
	// Given a mouse binding with a modifier and a reversed direction
	binding := input_mouse_binding(.Left, {.Shift}, direction = -1)

	// When
	text, encoded := input_binding_to_string(binding)
	defer delete(text)
	decoded, decoded_ok := input_binding_from_string(text)

	// Then both survive the round trip
	testing.expect_value(t, encoded, true)
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, text, "mouse:Left+Shift:-1")
	testing.expect_value(t, decoded, binding)
}

@(test)
input_binding_from_string_accepts_text_without_a_direction :: proc(t: ^testing.T) {
	// Given text from an older binding file
	decoded, decoded_ok := input_binding_from_string("keyboard:Space+Control")

	// Then it loads with the default direction
	testing.expect_value(t, decoded_ok, true)
	testing.expect_value(t, decoded, Input_Binding(input_keyboard_binding(.Space, {.Control})))
}
