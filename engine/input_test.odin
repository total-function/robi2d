package engine

import "core:sync"
import "core:testing"

import k2 "../vendor/karl2d"

Test_Action :: enum {
	Jump,
	Fire,
	Move_X,
}

// _input_test_keyboard_state is the karl2d state that keyboard queries read. The
// unit tests install it with k2.set_internal_state, like the integration fake.
@(private)
_input_test_keyboard_state: k2.State

// _input_test_keyboard_mutex serializes the chord tests that replace the karl2d
// state. No other engine unit test calls karl2d.
@(private)
_input_test_keyboard_mutex: sync.Mutex

@(private)
_input_test_keyboard_set :: proc(held, went_down, went_up: []Keyboard_Key) {
	_input_test_keyboard_state = {}
	for key in held {
		_input_test_keyboard_state.key_is_held[key] = true
	}
	for key in went_down {
		_input_test_keyboard_state.key_went_down[key] = true
	}
	for key in went_up {
		_input_test_keyboard_state.key_went_up[key] = true
	}
	k2.set_internal_state(&_input_test_keyboard_state)
}

@(private)
_input_test_chord_map :: proc() -> Input_Action_Map(Test_Action) {
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	binding, ok := input_chord_binding([]Keyboard_Key{.Left_Control, .S})
	assert(ok, "test chord should be valid")
	input_bind(&input_action_map, Test_Action.Fire, binding)
	return input_action_map
}

@(test)
input_block_layers_blocks_given_layers :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager

	// When
	input_block_layers(&input_manager, {.Cinematic, .UI})

	// Then
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(t, !input_is_layer_active(input_manager, .UI), "UI should be blocked")
	testing.expect(t, input_is_layer_active(input_manager, .Dialog), "Dialog should stay active")
	testing.expect(
		t,
		input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay active",
	)
	testing.expect(t, input_is_layer_active(input_manager, .Global), "Global should stay active")
}

@(test)
input_block_layers_empty_blocks_nothing :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager

	// When
	input_block_layers(&input_manager, {})

	// Then
	for layer in Input_Layer {
		testing.expect(
			t,
			input_is_layer_active(input_manager, layer),
			"layer should remain active",
		)
	}
}

@(test)
input_block_layers_accumulates_previous :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_block_layers(&input_manager, {.Cinematic})

	// When
	input_block_layers(&input_manager, {.UI})

	// Then
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .UI),
		"UI should be blocked after second call",
	)
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked after second call",
	)
}

@(test)
input_block_other_layers_blocks_all_but_one :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager

	// When
	input_block_other_layers(&input_manager, .Dialog)

	// Then
	testing.expect(t, input_is_layer_active(input_manager, .Dialog), "Dialog should stay active")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(t, !input_is_layer_active(input_manager, .UI), "UI should be blocked")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should be blocked",
	)
	testing.expect(t, !input_is_layer_active(input_manager, .Global), "Global should be blocked")
}

@(test)
input_unblock_layers_restores_given_layers :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_block_layers(&input_manager, {.Cinematic, .UI, .Gameplay})

	// When
	input_unblock_layers(&input_manager, {.UI})

	// Then
	testing.expect(t, input_is_layer_active(input_manager, .UI), "UI should be unblocked")
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked",
	)
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
	testing.expect(t, input_is_layer_active(input_manager, .Dialog), "Dialog should stay active")
}

@(test)
input_unblock_layers_empty_is_no_op :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_block_layers(&input_manager, {.Gameplay})

	// When
	input_unblock_layers(&input_manager, {})

	// Then
	testing.expect(
		t,
		!input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
}

@(test)
input_clear_layer_blocks_restores_all :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_block_other_layers(&input_manager, .UI)

	// When
	input_clear_layer_blocks(&input_manager)

	// Then
	for layer in Input_Layer {
		testing.expect(
			t,
			input_is_layer_active(input_manager, layer),
			"layer should be active after clear",
		)
	}
}

@(test)
input_is_layer_active_default_all_active :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager

	// When/Then
	for layer in Input_Layer {
		testing.expect(
			t,
			input_is_layer_active(input_manager, layer),
			"fresh manager should have all layers active",
		)
	}
}

@(test)
input_consume_peripheral_event_clears_pending :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {.Mouse, .Keyboard}

	// When
	input_consume_peripheral_event(&input_manager, .Mouse)

	// Then
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be consumed",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should remain pending",
	)
}

@(test)
input_has_peripheral_event_to_process_reports_pending :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	// When
	present := input_has_peripheral_event_to_process(input_manager, .Gamepad)
	absent := input_has_peripheral_event_to_process(input_manager, .Keyboard)

	// Then
	testing.expect(t, present, "Gamepad should be pending")
	testing.expect(t, !absent, "Keyboard should not be pending")

	// When
	input_consume_peripheral_event(&input_manager, .Gamepad)
	consumed := input_has_peripheral_event_to_process(input_manager, .Gamepad)

	// Then
	testing.expect(t, !consumed, "Gamepad should not be pending after consume")
}

@(test)
input_begin_sets_peripheral_for_keyboard_events :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	events := []Event{Event_Key_Went_Down{}, Event_Key_Went_Up{}}

	// When
	_input_begin(&input_manager, events)

	// Then
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
input_begin_sets_peripheral_for_mouse_events :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	events := []Event {
		Event_Mouse_Button_Went_Down{},
		Event_Mouse_Button_Went_Up{},
		Event_Mouse_Move{},
		Event_Mouse_Wheel{},
	}

	// When
	_input_begin(&input_manager, events)

	// Then
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
input_begin_sets_peripheral_for_gamepad_events :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	events := []Event{Event_Gamepad_Button_Went_Down{}, Event_Gamepad_Button_Went_Up{}}

	// When
	_input_begin(&input_manager, events)

	// Then
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
}

@(test)
input_begin_combines_multiple_peripherals :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	events := []Event{Event_Key_Went_Down{}, Event_Mouse_Move{}, Event_Gamepad_Button_Went_Down{}}

	// When
	_input_begin(&input_manager, events)

	// Then
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
}

@(test)
input_begin_ignores_unrelated_and_resets :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	// When
	events := []Event{Event_Close_Window_Requested{}, Event_Screen_Resize{}}
	_input_begin(&input_manager, events)

	// Then
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be reset",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)

	// When
	keyboard_events := []Event{Event_Key_Went_Up{}}
	_input_begin(&input_manager, keyboard_events)

	// Then
	testing.expect(
		t,
		input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending after keyboard events",
	)
	testing.expect(
		t,
		!input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending after keyboard events",
	)
}

@(test)
mouse_get_wheel_delta_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	// When
	delta := mouse_get_wheel_delta(&input_manager, .Gameplay)

	// Then
	testing.expect(t, delta == 0, "wheel delta should be zero when layer is blocked")
}

@(test)
mouse_get_wheel_delta_returns_zero_when_mouse_consumed :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {}

	// When
	delta := mouse_get_wheel_delta(&input_manager, .Gameplay)

	// Then
	testing.expect(t, delta == 0, "wheel delta should be zero when mouse events are consumed")
}

@(test)
gamepad_get_axis_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	// Given
	input_manager: Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	// When
	axis := gamepad_get_axis(&input_manager, .Gameplay, 0, .Left_Stick_Y, 0.2)

	// Then
	testing.expect(t, axis == 0, "axis should be zero when layer is blocked")
}

@(test)
input_map_init_destroy :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)

	// When
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	// Then
	testing.expect(
		t,
		len(input_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"fresh map should have no bindings",
	)
	testing.expect(
		t,
		input_action_map.deadzone == GAMEPAD_DEFAULT_DEADZONE,
		"deadzone should default to GAMEPAD_DEFAULT_DEADZONE",
	)
}

@(test)
input_bind_adds_binding :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	binding := input_keyboard_binding(.Space)

	// When
	input_bind(&input_action_map, Test_Action.Fire, binding)

	// Then
	bindings := input_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 1, "Fire should have one binding")
	testing.expect(t, bindings[0] == binding, "bound binding should be returned")
}

@(test)
input_bind_accumulates_bindings :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	// When
	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_bind(
		&input_action_map,
		Test_Action.Fire,
		input_gamepad_button_binding(0, .Right_Face_Down),
	)

	// Then
	bindings := input_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 2, "Fire should have two bindings")
}

@(test)
input_unbind_removes_matching_binding :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	space_binding := input_keyboard_binding(.Space)
	enter_binding := input_keyboard_binding(.Enter)
	input_bind(&input_action_map, Test_Action.Jump, space_binding)
	input_bind(&input_action_map, Test_Action.Jump, enter_binding)

	// When
	found := input_unbind(&input_action_map, Test_Action.Jump, space_binding)

	// Then
	testing.expect(t, found, "unbind should find the matching binding")
	bindings := input_get_bindings(input_action_map, Test_Action.Jump)
	testing.expect(t, len(bindings) == 1, "Jump should have one binding left")
	testing.expect(t, bindings[0] == enter_binding, "remaining binding should be Enter")
}

@(test)
input_unbind_missing_binding_returns_false :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Jump, input_keyboard_binding(.Space))

	// When
	found := input_unbind(&input_action_map, Test_Action.Jump, input_keyboard_binding(.Enter))

	// Then
	testing.expect(t, !found, "unbind should not find a non-matching binding")
}

@(test)
input_clear_bindings_removes_all :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_bind(
		&input_action_map,
		Test_Action.Fire,
		input_gamepad_button_binding(0, .Right_Face_Down),
	)

	// When
	input_clear_bindings(&input_action_map, Test_Action.Fire)

	// Then
	testing.expect(
		t,
		len(input_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"Fire should have no bindings after clear",
	)
}

@(test)
input_action_is_held_returns_false_when_layer_blocked :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_manager: Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	// When
	held := input_action_is_held(input_action_map, &input_manager, .Gameplay, Test_Action.Fire)

	// Then
	testing.expect(t, !held, "action should not be held when layer is blocked")
}

@(test)
input_action_is_held_returns_false_without_bindings :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager

	// When
	held := input_action_is_held(input_action_map, &input_manager, .Gameplay, Test_Action.Jump)

	// Then
	testing.expect(t, !held, "action with no bindings should not be held")
}

@(test)
input_action_went_down_returns_false_when_layer_blocked :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_manager: Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	// When
	went_down := input_action_went_down(
		input_action_map,
		&input_manager,
		.Gameplay,
		Test_Action.Fire,
	)

	// Then
	testing.expect(t, !went_down, "action should not go down when layer is blocked")
}

@(test)
input_action_went_down_returns_false_when_peripheral_consumed :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {}

	// When
	went_down := input_action_went_down(
		input_action_map,
		&input_manager,
		.Gameplay,
		Test_Action.Fire,
	)

	// Then
	testing.expect(t, !went_down, "action should not go down when peripheral events are consumed")
}

@(test)
input_action_went_up_returns_false_when_peripheral_consumed :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Fire, input_keyboard_binding(.Space))
	input_manager: Input_Manager
	input_manager.peripheral_events_to_process = {}

	// When
	went_up := input_action_went_up(input_action_map, &input_manager, .Gameplay, Test_Action.Fire)

	// Then
	testing.expect(t, !went_up, "action should not go up when peripheral events are consumed")
}

@(test)
input_action_axis_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_bind(&input_action_map, Test_Action.Move_X, input_gamepad_axis_binding(0, .Left_Stick_X))
	input_manager: Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	// When
	axis := input_action_axis(input_action_map, &input_manager, .Gameplay, Test_Action.Move_X)

	// Then
	testing.expect(t, axis == 0, "axis should be zero when layer is blocked")
}

@(test)
input_action_axis_returns_zero_without_bindings :: proc(t: ^testing.T) {
	// Given
	input_action_map: Input_Action_Map(Test_Action)
	input_map_init(&input_action_map)
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager

	// When
	axis := input_action_axis(input_action_map, &input_manager, .Gameplay, Test_Action.Move_X)

	// Then
	testing.expect(t, axis == 0, "axis should be zero with no bindings")
}

@(test)
input_camera_map_init_applies_defaults :: proc(t: ^testing.T) {
	// Given
	camera_action_map: Input_Action_Map(Input_Camera_Action)

	// When
	input_camera_map_init(&camera_action_map)
	defer input_map_destroy(&camera_action_map)

	// Then
	move_x_bindings := input_get_bindings(camera_action_map, Input_Camera_Action.Move_X)
	testing.expect(t, len(move_x_bindings) == 5, "Move_X should have five default bindings")
	testing.expect(
		t,
		move_x_bindings[0] == input_keyboard_binding(.D),
		"first Move_X binding should be the D key",
	)
	testing.expect(
		t,
		len(input_get_bindings(camera_action_map, Input_Camera_Action.Move_Y)) == 5,
		"Move_Y should have five default bindings",
	)
	testing.expect(
		t,
		len(input_get_bindings(camera_action_map, Input_Camera_Action.Rotate)) == 3,
		"Rotate should have three default bindings",
	)
	testing.expect(
		t,
		len(input_get_bindings(camera_action_map, Input_Camera_Action.Zoom_In)) == 3,
		"Zoom_In should have three default bindings",
	)
	testing.expect(
		t,
		len(input_get_bindings(camera_action_map, Input_Camera_Action.Zoom_Out)) == 3,
		"Zoom_Out should have three default bindings",
	)
	testing.expect(
		t,
		len(input_get_bindings(camera_action_map, Input_Camera_Action.Reset)) == 2,
		"Reset should have two default bindings",
	)
}

@(test)
input_camera_map_bind_defaults_restores_after_clear :: proc(t: ^testing.T) {
	// Given
	camera_action_map: Input_Action_Map(Input_Camera_Action)
	input_camera_map_init(&camera_action_map)
	defer input_map_destroy(&camera_action_map)

	// When
	input_clear_bindings(&camera_action_map, Input_Camera_Action.Rotate)
	input_camera_map_bind_defaults(&camera_action_map)

	// Then
	bindings := input_get_bindings(camera_action_map, Input_Camera_Action.Rotate)
	testing.expect(t, len(bindings) == 3, "Rotate should have its defaults restored")
}

@(test)
input_layer_add_hands_out_different_custom_slots :: proc(t: ^testing.T) {
	// Given an empty input manager
	input_manager: Input_Manager

	// When two custom layers are added
	first, first_added := input_layer_add(&input_manager, "HUD")
	second, second_added := input_layer_add(&input_manager, "Minimap")

	// Then both adds succeed and use different slots
	testing.expect_value(t, first_added, true)
	testing.expect_value(t, second_added, true)
	testing.expect_value(t, first, Input_Layer.Custom_1)
	testing.expect_value(t, second, Input_Layer.Custom_2)
}

@(test)
input_layer_name_round_trips_custom_names :: proc(t: ^testing.T) {
	// Given a manager with one custom layer
	input_manager: Input_Manager
	layer, added := input_layer_add(&input_manager, "HUD")
	testing.expect_value(t, added, true)

	// When the name is read back with a built-in layer name
	name, found := input_layer_name(&input_manager, layer)
	builtin_name, builtin_found := input_layer_name(&input_manager, .Gameplay)

	// Then both names match
	testing.expect_value(t, found, true)
	testing.expect_value(t, name, "HUD")
	testing.expect_value(t, builtin_found, true)
	testing.expect_value(t, builtin_name, "Gameplay")
}

@(test)
input_layer_blocked_custom_layer_is_inactive :: proc(t: ^testing.T) {
	// Given a manager with a custom layer
	input_manager: Input_Manager
	layer, added := input_layer_add(&input_manager, "Cutscene")
	testing.expect_value(t, added, true)

	// When that layer is blocked
	input_block_layers(&input_manager, {layer})

	// Then the custom layer is inactive and the others stay active
	testing.expect_value(t, input_is_layer_active(input_manager, layer), false)
	testing.expect_value(t, input_is_layer_active(input_manager, .Gameplay), true)

	// When it is unblocked again
	input_unblock_layers(&input_manager, {layer})

	// Then it is active
	testing.expect_value(t, input_is_layer_active(input_manager, layer), true)
}

@(test)
input_layer_add_returns_false_when_the_table_is_full :: proc(t: ^testing.T) {
	// Given a manager with every custom slot claimed
	input_manager: Input_Manager
	for slot in 0 ..< INPUT_CUSTOM_LAYER_COUNT {
		_, added := input_layer_add(&input_manager, "Layer")
		testing.expectf(t, added, "slot %d should be available", slot)
	}

	// When one more layer is added
	layer, added := input_layer_add(&input_manager, "Overflow")

	// Then the add fails and hands out no layer
	testing.expect_value(t, added, false)
	testing.expect_value(t, layer, Input_Layer.Cinematic)
}

@(test)
input_chord_is_held_needs_every_key :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{})

	// When only one chord key is held
	_input_test_keyboard_set([]Keyboard_Key{.S}, nil, nil)

	// Then the action is not held
	testing.expect_value(
		t,
		input_action_is_held(input_action_map, &input_manager, .Gameplay, .Fire),
		false,
	)

	// When every chord key is held
	_input_test_keyboard_set([]Keyboard_Key{.Left_Control, .S}, nil, nil)

	// Then the action is held
	testing.expect_value(
		t,
		input_action_is_held(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_down_accepts_either_press_order :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager

	// When the first key was held and the second went down
	_input_test_keyboard_set([]Keyboard_Key{.Left_Control, .S}, []Keyboard_Key{.S}, nil)
	_input_begin(&input_manager, []Event{Event_Key_Went_Down{key = .S}})

	// Then the chord went down
	testing.expect_value(
		t,
		input_action_went_down(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)

	// When the second key was held and the first went down
	_input_test_keyboard_set([]Keyboard_Key{.Left_Control, .S}, []Keyboard_Key{.Left_Control}, nil)
	_input_begin(&input_manager, []Event{Event_Key_Went_Down{key = .Left_Control}})

	// Then the chord went down
	testing.expect_value(
		t,
		input_action_went_down(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_down_needs_every_key_held :: proc(t: ^testing.T) {
	// Given one chord key is still up
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager
	_input_test_keyboard_set([]Keyboard_Key{.S}, []Keyboard_Key{.S}, nil)
	_input_begin(&input_manager, []Event{Event_Key_Went_Down{key = .S}})

	// When the chord query runs
	went_down := input_action_went_down(input_action_map, &input_manager, .Gameplay, .Fire)

	// Then the missing key stops the chord
	testing.expect_value(t, went_down, false)
}

@(test)
input_chord_went_up_accepts_either_release_order :: proc(t: ^testing.T) {
	// Given a chord action and a fake keyboard
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager

	// When Control goes up while S stays held
	_input_test_keyboard_set([]Keyboard_Key{.S}, nil, []Keyboard_Key{.Left_Control})
	_input_begin(&input_manager, []Event{Event_Key_Went_Up{key = .Left_Control}})

	// Then the chord went up
	testing.expect_value(
		t,
		input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)

	// When S goes up while Control stays held
	_input_test_keyboard_set([]Keyboard_Key{.Left_Control}, nil, []Keyboard_Key{.S})
	_input_begin(&input_manager, []Event{Event_Key_Went_Up{key = .S}})

	// Then the chord went up
	testing.expect_value(
		t,
		input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire),
		true,
	)
}

@(test)
input_chord_went_up_ignores_a_later_release :: proc(t: ^testing.T) {
	// Given the chord broke on an earlier frame
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager
	_input_test_keyboard_set(nil, nil, []Keyboard_Key{.S})
	_input_begin(&input_manager, []Event{Event_Key_Went_Up{key = .S}})

	// When another key goes up
	went_up := input_action_went_up(input_action_map, &input_manager, .Gameplay, .Fire)

	// Then the chord does not report a second release
	testing.expect_value(t, went_up, false)
}

@(test)
input_chord_contributes_no_axis_value :: proc(t: ^testing.T) {
	// Given a held chord action
	sync.mutex_lock(&_input_test_keyboard_mutex)
	defer sync.mutex_unlock(&_input_test_keyboard_mutex)

	input_action_map := _input_test_chord_map()
	defer input_map_destroy(&input_action_map)

	input_manager: Input_Manager
	_input_begin(&input_manager, []Event{})
	_input_test_keyboard_set([]Keyboard_Key{.Left_Control, .S}, nil, nil)

	// When the axis is read
	axis := input_action_axis(input_action_map, &input_manager, .Gameplay, .Fire)

	// Then the chord adds no direction
	testing.expect_value(t, axis, 0)
}

@(test)
input_map_swap_exchanges_two_maps :: proc(t: ^testing.T) {
	// Given two maps that bind the same action to different keys
	map_a: Input_Action_Map(Test_Action)
	input_map_init(&map_a)
	defer input_map_destroy(&map_a)
	map_b: Input_Action_Map(Test_Action)
	input_map_init(&map_b)
	defer input_map_destroy(&map_b)

	input_bind(&map_a, Test_Action.Fire, input_keyboard_binding(.Space))
	input_bind(&map_b, Test_Action.Fire, input_keyboard_binding(.Enter))

	// When the maps are swapped
	input_map_swap(&map_a, &map_b)

	// Then each map holds the other map's binding
	a_bindings := input_get_bindings(map_a, Test_Action.Fire)
	b_bindings := input_get_bindings(map_b, Test_Action.Fire)
	testing.expect_value(t, len(a_bindings), 1)
	testing.expect_value(t, len(b_bindings), 1)
	testing.expect_value(t, a_bindings[0], Input_Binding(input_keyboard_binding(.Enter)))
	testing.expect_value(t, b_bindings[0], Input_Binding(input_keyboard_binding(.Space)))

	// When the maps are swapped back
	input_map_swap(&map_a, &map_b)

	// Then the original bindings return
	a_bindings = input_get_bindings(map_a, Test_Action.Fire)
	b_bindings = input_get_bindings(map_b, Test_Action.Fire)
	testing.expect_value(t, a_bindings[0], Input_Binding(input_keyboard_binding(.Space)))
	testing.expect_value(t, b_bindings[0], Input_Binding(input_keyboard_binding(.Enter)))
}
