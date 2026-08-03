package tests_engine

import "core:testing"

import under_test "../../engine"

@(test)
test_input_manager_block_layers_blocks_given_layers :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_manager_block_layers(&input_manager, {.Cinematic, .UI})

	//Then
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .UI),
		"UI should be blocked",
	)
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay active",
	)
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .Global),
		"Global should stay active",
	)
}

@(test)
test_input_manager_block_layers_empty_blocks_nothing :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_manager_block_layers(&input_manager, {})

	//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_manager_is_layer_active(input_manager, layer),
			"layer should remain active",
		)
	}
}

@(test)
test_input_manager_block_layers_accumulates_previous :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_manager_block_layers(&input_manager, {.Cinematic})

	//When
	under_test.input_manager_block_layers(&input_manager, {.UI})

	//Then
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .UI),
		"UI should be blocked after second call",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked after second call",
	)
}

@(test)
test_input_manager_block_other_layers_blocks_all_but_one :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_manager_block_other_layers(&input_manager, .Dialog)

	//Then
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .UI),
		"UI should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Gameplay),
		"Gameplay should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Global),
		"Global should be blocked",
	)
}

@(test)
test_input_manager_unblock_layers_restores_given_layers :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_manager_block_layers(&input_manager, {.Cinematic, .UI, .Gameplay})

	//When
	under_test.input_manager_unblock_layers(&input_manager, {.UI})

	//Then
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .UI),
		"UI should be unblocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked",
	)
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
	testing.expect(
		t,
		under_test.input_manager_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
}

@(test)
test_input_manager_unblock_layers_empty_is_no_op :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_manager_block_layers(&input_manager, {.Gameplay})

	//When
	under_test.input_manager_unblock_layers(&input_manager, {})

	//Then
	testing.expect(
		t,
		!under_test.input_manager_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
}

@(test)
test_mouse_get_wheel_delta_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	//When
	delta := under_test.mouse_get_wheel_delta(&input_manager, .Gameplay)

	//Then
	testing.expect(t, delta == 0, "wheel delta should be zero when layer is blocked")
}

@(test)
test_mouse_get_wheel_delta_returns_zero_when_mouse_consumed :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {}

	//When
	delta := under_test.mouse_get_wheel_delta(&input_manager, .Gameplay)

	//Then
	testing.expect(t, delta == 0, "wheel delta should be zero when mouse events are consumed")
}

@(test)
test_gamepad_get_axis_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	//When
	axis := under_test.gamepad_get_axis(&input_manager, .Gameplay, 0, .Left_Stick_Y, 0.2)

	//Then
	testing.expect(t, axis == 0, "axis should be zero when layer is blocked")
}

@(test)
test_input_manager_clear_layer_blocks_restores_all :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_manager_block_other_layers(&input_manager, .UI)

	//When
	under_test.input_manager_clear_layer_blocks(&input_manager)

	//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_manager_is_layer_active(input_manager, layer),
			"layer should be active after clear",
		)
	}
}

@(test)
test_input_manager_is_layer_active_default_all_active :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_manager_is_layer_active(input_manager, layer),
			"fresh manager should have all layers active",
		)
	}
}

@(test)
test_input_manager_consume_peripheral_event :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Mouse, .Keyboard}

	//When
	under_test.input_manager_consume_peripheral_event(&input_manager, .Mouse)

	//Then
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be consumed",
	)
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should remain pending",
	)
}

@(test)
test_input_manager_has_peripheral_event_to_process :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	//When
	present := under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad)
	absent := under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard)

	//Then
	testing.expect(t, present, "Gamepad should be pending")
	testing.expect(t, !absent, "Keyboard should not be pending")

	//When
	under_test.input_manager_consume_peripheral_event(&input_manager, .Gamepad)
	consumed := under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad)

	//Then
	testing.expect(t, !consumed, "Gamepad should not be pending after consume")
}

@(test)
test_input_manager_begin_sets_peripheral_for_keyboard_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event{under_test.Event_Key_Went_Down{}, under_test.Event_Key_Went_Up{}}

	//When
	under_test.input_manager_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
test_input_manager_begin_sets_peripheral_for_mouse_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Button_Went_Down{},
		under_test.Event_Mouse_Button_Went_Up{},
		under_test.Event_Mouse_Move{},
		under_test.Event_Mouse_Wheel{},
	}

	//When
	under_test.input_manager_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
test_input_manager_begin_sets_peripheral_for_gamepad_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Gamepad_Button_Went_Down{},
		under_test.Event_Gamepad_Button_Went_Up{},
	}

	//When
	under_test.input_manager_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
}

@(test)
test_input_manager_begin_combines_multiple_peripherals :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Key_Went_Down{},
		under_test.Event_Mouse_Move{},
		under_test.Event_Gamepad_Button_Went_Down{},
	}

	//When
	under_test.input_manager_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
}

@(test)
test_input_manager_begin_ignores_unrelated_and_resets :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	//When
	events := []under_test.Event {
		under_test.Event_Close_Window_Requested{},
		under_test.Event_Screen_Resize{},
	}
	under_test.input_manager_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be reset",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)

	//When
	keyboard_events := []under_test.Event{under_test.Event_Key_Went_Up{}}
	under_test.input_manager_begin_from_events(&input_manager, keyboard_events)

	//Then
	testing.expect(
		t,
		under_test.input_manager_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending after keyboard events",
	)
	testing.expect(
		t,
		!under_test.input_manager_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending after keyboard events",
	)
}
