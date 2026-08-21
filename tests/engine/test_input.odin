package tests_engine

import "core:testing"

import under_test "../../engine"

Test_Action :: enum {
	Jump,
	Fire,
	Move_X,
}

@(test)
test_input_block_layers_blocks_given_layers :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_block_layers(&input_manager, {.Cinematic, .UI})

	//Then
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .UI),
		"UI should be blocked",
	)
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay active",
	)
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .Global),
		"Global should stay active",
	)
}

@(test)
test_input_block_layers_empty_blocks_nothing :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_block_layers(&input_manager, {})

	//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_is_layer_active(input_manager, layer),
			"layer should remain active",
		)
	}
}

@(test)
test_input_block_layers_accumulates_previous :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_block_layers(&input_manager, {.Cinematic})

	//When
	under_test.input_block_layers(&input_manager, {.UI})

	//Then
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .UI),
		"UI should be blocked after second call",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked after second call",
	)
}

@(test)
test_input_block_other_layers_blocks_all_but_one :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When
	under_test.input_block_other_layers(&input_manager, .Dialog)

	//Then
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .UI),
		"UI should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should be blocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Global),
		"Global should be blocked",
	)
}

@(test)
test_input_unblock_layers_restores_given_layers :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_block_layers(&input_manager, {.Cinematic, .UI, .Gameplay})

	//When
	under_test.input_unblock_layers(&input_manager, {.UI})

	//Then
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .UI),
		"UI should be unblocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Cinematic),
		"Cinematic should stay blocked",
	)
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
	testing.expect(
		t,
		under_test.input_is_layer_active(input_manager, .Dialog),
		"Dialog should stay active",
	)
}

@(test)
test_input_unblock_layers_empty_is_no_op :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_block_layers(&input_manager, {.Gameplay})

	//When
	under_test.input_unblock_layers(&input_manager, {})

	//Then
	testing.expect(
		t,
		!under_test.input_is_layer_active(input_manager, .Gameplay),
		"Gameplay should stay blocked",
	)
}

@(test)
test_input_clear_layer_blocks_restores_all :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	under_test.input_block_other_layers(&input_manager, .UI)

	//When
	under_test.input_clear_layer_blocks(&input_manager)

	//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_is_layer_active(input_manager, layer),
			"layer should be active after clear",
		)
	}
}

@(test)
test_input_is_layer_active_default_all_active :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager

	//When//Then
	for layer in under_test.Input_Layer {
		testing.expect(
			t,
			under_test.input_is_layer_active(input_manager, layer),
			"fresh manager should have all layers active",
		)
	}
}

@(test)
test_input_consume_peripheral_event :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Mouse, .Keyboard}

	//When
	under_test.input_consume_peripheral_event(&input_manager, .Mouse)

	//Then
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be consumed",
	)
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should remain pending",
	)
}

@(test)
test_input_has_peripheral_event_to_process :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	//When
	present := under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad)
	absent := under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard)

	//Then
	testing.expect(t, present, "Gamepad should be pending")
	testing.expect(t, !absent, "Keyboard should not be pending")

	//When
	under_test.input_consume_peripheral_event(&input_manager, .Gamepad)
	consumed := under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad)

	//Then
	testing.expect(t, !consumed, "Gamepad should not be pending after consume")
}

@(test)
test_input_begin_sets_peripheral_for_keyboard_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event{under_test.Event_Key_Went_Down{}, under_test.Event_Key_Went_Up{}}

	//When
	under_test.input_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
test_input_begin_sets_peripheral_for_mouse_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Mouse_Button_Went_Down{},
		under_test.Event_Mouse_Button_Went_Up{},
		under_test.Event_Mouse_Move{},
		under_test.Event_Mouse_Wheel{},
	}

	//When
	under_test.input_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending",
	)
}

@(test)
test_input_begin_sets_peripheral_for_gamepad_events :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Gamepad_Button_Went_Down{},
		under_test.Event_Gamepad_Button_Went_Up{},
	}

	//When
	under_test.input_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)
}

@(test)
test_input_begin_combines_multiple_peripherals :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	events := []under_test.Event {
		under_test.Event_Key_Went_Down{},
		under_test.Event_Mouse_Move{},
		under_test.Event_Gamepad_Button_Went_Down{},
	}

	//When
	under_test.input_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending",
	)
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should be pending",
	)
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be pending",
	)
}

@(test)
test_input_begin_ignores_unrelated_and_resets :: proc(t: ^testing.T) {
	//Given
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {.Gamepad}

	//When
	events := []under_test.Event {
		under_test.Event_Close_Window_Requested{},
		under_test.Event_Screen_Resize{},
	}
	under_test.input_begin_from_events(&input_manager, events)

	//Then
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should be reset",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should not be pending",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Mouse),
		"Mouse should not be pending",
	)

	//When
	keyboard_events := []under_test.Event{under_test.Event_Key_Went_Up{}}
	under_test.input_begin_from_events(&input_manager, keyboard_events)

	//Then
	testing.expect(
		t,
		under_test.input_has_peripheral_event_to_process(input_manager, .Keyboard),
		"Keyboard should be pending after keyboard events",
	)
	testing.expect(
		t,
		!under_test.input_has_peripheral_event_to_process(input_manager, .Gamepad),
		"Gamepad should not be pending after keyboard events",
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
test_input_map_init_destroy :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)

	//When
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	//Then
	testing.expect(
		t,
		len(under_test.input_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"fresh map should have no bindings",
	)
	testing.expect(
		t,
		input_action_map.deadzone == under_test.GAMEPAD_DEFAULT_DEADZONE,
		"deadzone should default to GAMEPAD_DEFAULT_DEADZONE",
	)
}

@(test)
test_input_bind_adds_binding :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	binding := under_test.input_keyboard_binding(.Space)

	//When
	under_test.input_bind(&input_action_map, Test_Action.Fire, binding)

	//Then
	bindings := under_test.input_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 1, "Fire should have one binding")
	testing.expect(t, bindings[0] == binding, "bound binding should be returned")
}

@(test)
test_input_bind_accumulates_bindings :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	//When
	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	under_test.input_bind(
		&input_action_map,
		Test_Action.Fire,
		under_test.input_gamepad_button_binding(0, .Right_Face_Down),
	)

	//Then
	bindings := under_test.input_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 2, "Fire should have two bindings")
}

@(test)
test_input_unbind_removes_matching_binding :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	space_binding := under_test.input_keyboard_binding(.Space)
	enter_binding := under_test.input_keyboard_binding(.Enter)
	under_test.input_bind(&input_action_map, Test_Action.Jump, space_binding)
	under_test.input_bind(&input_action_map, Test_Action.Jump, enter_binding)

	//When
	found := under_test.input_unbind(&input_action_map, Test_Action.Jump, space_binding)

	//Then
	testing.expect(t, found, "unbind should find the matching binding")
	bindings := under_test.input_get_bindings(input_action_map, Test_Action.Jump)
	testing.expect(t, len(bindings) == 1, "Jump should have one binding left")
	testing.expect(t, bindings[0] == enter_binding, "remaining binding should be Enter")
}

@(test)
test_input_unbind_missing_binding_returns_false :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Jump, under_test.input_keyboard_binding(.Space))

	//When
	found := under_test.input_unbind(
		&input_action_map,
		Test_Action.Jump,
		under_test.input_keyboard_binding(.Enter),
	)

	//Then
	testing.expect(t, !found, "unbind should not find a non-matching binding")
}

@(test)
test_input_clear_bindings_removes_all :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	under_test.input_bind(
		&input_action_map,
		Test_Action.Fire,
		under_test.input_gamepad_button_binding(0, .Right_Face_Down),
	)

	//When
	under_test.input_clear_bindings(&input_action_map, Test_Action.Fire)

	//Then
	testing.expect(
		t,
		len(under_test.input_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"Fire should have no bindings after clear",
	)
}

@(test)
test_input_action_is_held_returns_false_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	input_manager: under_test.Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	//When
	held := under_test.input_action_is_held(input_action_map, &input_manager, .Gameplay, Test_Action.Fire)

	//Then
	testing.expect(t, !held, "action should not be held when layer is blocked")
}

@(test)
test_input_action_is_held_returns_false_without_bindings :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager

	//When
	held := under_test.input_action_is_held(input_action_map, &input_manager, .Gameplay, Test_Action.Jump)

	//Then
	testing.expect(t, !held, "action with no bindings should not be held")
}

@(test)
test_input_action_went_down_returns_false_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	input_manager: under_test.Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	//When
	went_down := under_test.input_action_went_down(
		input_action_map,
		&input_manager,
		.Gameplay,
		Test_Action.Fire,
	)

	//Then
	testing.expect(t, !went_down, "action should not go down when layer is blocked")
}

@(test)
test_input_action_went_down_returns_false_when_peripheral_consumed :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {}

	//When
	went_down := under_test.input_action_went_down(
		input_action_map,
		&input_manager,
		.Gameplay,
		Test_Action.Fire,
	)

	//Then
	testing.expect(t, !went_down, "action should not go down when peripheral events are consumed")
}

@(test)
test_input_action_went_up_returns_false_when_peripheral_consumed :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(&input_action_map, Test_Action.Fire, under_test.input_keyboard_binding(.Space))
	input_manager: under_test.Input_Manager
	input_manager.peripheral_events_to_process = {}

	//When
	went_up := under_test.input_action_went_up(
		input_action_map,
		&input_manager,
		.Gameplay,
		Test_Action.Fire,
	)

	//Then
	testing.expect(t, !went_up, "action should not go up when peripheral events are consumed")
}

@(test)
test_input_action_axis_returns_zero_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	under_test.input_bind(
		&input_action_map,
		Test_Action.Move_X,
		under_test.input_gamepad_axis_binding(0, .Left_Stick_X),
	)
	input_manager: under_test.Input_Manager
	input_manager.input_layer_block_set = {.Gameplay}

	//When
	axis := under_test.input_action_axis(input_action_map, &input_manager, .Gameplay, Test_Action.Move_X)

	//Then
	testing.expect(t, axis == 0, "axis should be zero when layer is blocked")
}

@(test)
test_input_action_axis_returns_zero_without_bindings :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_map_init(&input_action_map)
	defer under_test.input_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager

	//When
	axis := under_test.input_action_axis(input_action_map, &input_manager, .Gameplay, Test_Action.Move_X)

	//Then
	testing.expect(t, axis == 0, "axis should be zero with no bindings")
}

@(test)
test_input_camera_map_init_applies_defaults :: proc(t: ^testing.T) {
	//Given
	camera_action_map: under_test.Input_Action_Map(under_test.Input_Camera_Action)

	//When
	under_test.input_camera_map_init(&camera_action_map)
	defer under_test.input_map_destroy(&camera_action_map)

	//Then
	move_x_bindings := under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Move_X)
	testing.expect(t, len(move_x_bindings) == 5, "Move_X should have five default bindings")
	testing.expect(
		t,
		move_x_bindings[0] == under_test.input_keyboard_binding(.D),
		"first Move_X binding should be the D key",
	)
	testing.expect(
		t,
		len(under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Move_Y)) == 5,
		"Move_Y should have five default bindings",
	)
	testing.expect(
		t,
		len(under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Rotate)) == 3,
		"Rotate should have three default bindings",
	)
	testing.expect(
		t,
		len(under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Zoom_In)) == 3,
		"Zoom_In should have three default bindings",
	)
	testing.expect(
		t,
		len(under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Zoom_Out)) == 3,
		"Zoom_Out should have three default bindings",
	)
	testing.expect(
		t,
		len(under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Reset)) == 2,
		"Reset should have two default bindings",
	)
}

@(test)
test_input_camera_map_bind_defaults_restores_after_clear :: proc(t: ^testing.T) {
	//Given
	camera_action_map: under_test.Input_Action_Map(under_test.Input_Camera_Action)
	under_test.input_camera_map_init(&camera_action_map)
	defer under_test.input_map_destroy(&camera_action_map)

	//When
	under_test.input_clear_bindings(&camera_action_map, under_test.Input_Camera_Action.Rotate)
	under_test.input_camera_map_bind_defaults(&camera_action_map)

	//Then
	bindings := under_test.input_get_bindings(camera_action_map, under_test.Input_Camera_Action.Rotate)
	testing.expect(t, len(bindings) == 3, "Rotate should have its defaults restored")
}
