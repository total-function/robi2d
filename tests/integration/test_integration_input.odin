package tests_integration

import "core:testing"

import under_test "../../engine"
import k2 "../../vendor/karl2d"

Input_Test_Action :: enum {
	Fire,
}

@(private)
_input_test_chord_map :: proc() -> under_test.Input_Action_Map(Input_Test_Action) {
	input_action_map: under_test.Input_Action_Map(Input_Test_Action)
	under_test.input_map_init(&input_action_map)
	binding, ok := under_test.input_chord_binding([]under_test.Keyboard_Key{.Left_Control, .S})
	assert(ok, "test chord should be valid")
	under_test.input_bind(&input_action_map, Input_Test_Action.Fire, binding)
	return input_action_map
}

// _input_test_set_keys replaces the fake keyboard state for one frame.
@(private)
_input_test_set_keys :: proc(held, went_down, went_up: []k2.Keyboard_Key) {
	fake_state.key_is_held = {}
	fake_state.key_went_down = {}
	fake_state.key_went_up = {}
	for key in held {
		fake_state.key_is_held[key] = true
	}
	for key in went_down {
		fake_state.key_went_down[key] = true
	}
	for key in went_up {
		fake_state.key_went_up[key] = true
	}
}

@(test)
input_chord_is_held_needs_every_key :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager

	// When only one chord key is held
	_input_test_set_keys([]k2.Keyboard_Key{.S}, nil, nil)

	// Then the action is not held
	testing.expect_value(
		t,
		under_test.input_action_is_held(input_action_map, &input_manager, .Gameplay, .Fire),
		false,
	)

	// When every chord key is held
	_input_test_set_keys([]k2.Keyboard_Key{.Left_Control, .S}, nil, nil)

	// Then the action is held
	testing.expect_value(
		t,
		under_test.input_action_is_held(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_down_accepts_either_press_order :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Keyboard}

	// When the first key was held and the second went down
	_input_test_set_keys([]k2.Keyboard_Key{.Left_Control, .S}, []k2.Keyboard_Key{.S}, nil)

	// Then the chord went down
	testing.expect_value(
		t,
		under_test.input_action_went_down(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)

	// When the second key was held and the first went down
	_input_test_set_keys(
		[]k2.Keyboard_Key{.Left_Control, .S},
		[]k2.Keyboard_Key{.Left_Control},
		nil,
	)

	// Then the chord went down
	testing.expect_value(
		t,
		under_test.input_action_went_down(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_down_needs_every_key_held :: proc(t: ^testing.T) {
	// Given one chord key is still up
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Keyboard}
	_input_test_set_keys([]k2.Keyboard_Key{.S}, []k2.Keyboard_Key{.S}, nil)

	// When the chord query runs
	went_down := under_test.input_action_went_down(
		input_action_map,
		&input_manager,
		.Gameplay,
		.Fire,
	)

	// Then the missing key stops the chord
	testing.expect_value(t, went_down, false)
}

@(test)
input_chord_went_up_accepts_either_release_order :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Keyboard}

	// When Control goes up while S stays held
	_input_test_set_keys([]k2.Keyboard_Key{.S}, nil, []k2.Keyboard_Key{.Left_Control})

	// Then the chord went up
	testing.expect_value(
		t,
		under_test.input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)

	// When S goes up while Control stays held
	_input_test_set_keys([]k2.Keyboard_Key{.Left_Control}, nil, []k2.Keyboard_Key{.S})

	// Then the chord went up
	testing.expect_value(
		t,
		under_test.input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_up_ignores_a_later_release :: proc(t: ^testing.T) {
	// Given the chord broke on an earlier frame
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Keyboard}
	_input_test_set_keys(nil, nil, []k2.Keyboard_Key{.S})

	// When another key goes up
	went_up := under_test.input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire)

	// Then the chord does not report a second release
	testing.expect_value(t, went_up, false)
}

@(test)
input_chord_contributes_no_axis_value :: proc(t: ^testing.T) {
	// Given a held chord action
	setup_fake_k2(1, {0, 0})
	input_action_map := _input_test_chord_map()
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager
	_input_test_set_keys([]k2.Keyboard_Key{.Left_Control, .S}, nil, nil)

	// When the axis is read
	axis := under_test.input_action_axis(input_action_map, &input_manager, .Gameplay, .Fire)

	// Then the chord adds no direction
	testing.expect_value(t, axis, 0)
}
