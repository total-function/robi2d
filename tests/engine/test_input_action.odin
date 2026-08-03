package tests_engine

import "core:testing"

import under_test "../../engine"

Test_Action :: enum {
	Jump,
	Fire,
	Move_X,
}

@(test)
test_input_action_map_init_destroy :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)

	//When
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	//Then
	testing.expect(
		t,
		len(under_test.input_action_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"fresh map should have no bindings",
	)
	testing.expect(
		t,
		input_action_map.deadzone == under_test.GAMEPAD_DEFAULT_DEADZONE,
		"deadzone should default to GAMEPAD_DEFAULT_DEADZONE",
	)
}

@(test)
test_input_action_bind_adds_binding :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	binding := under_test.keyboard_binding(.Space)

	//When
	under_test.input_action_bind(&input_action_map, Test_Action.Fire, binding)

	//Then
	bindings := under_test.input_action_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 1, "Fire should have one binding")
	testing.expect(t, bindings[0] == binding, "bound binding should be returned")
}

@(test)
test_input_action_bind_accumulates_bindings :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	//When
	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
	under_test.input_action_bind(
		&input_action_map,
		Test_Action.Fire,
		under_test.gamepad_button_binding(0, .Right_Face_Down),
	)

	//Then
	bindings := under_test.input_action_get_bindings(input_action_map, Test_Action.Fire)
	testing.expect(t, len(bindings) == 2, "Fire should have two bindings")
}

@(test)
test_input_action_unbind_removes_matching_binding :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	space_binding := under_test.keyboard_binding(.Space)
	enter_binding := under_test.keyboard_binding(.Enter)
	under_test.input_action_bind(&input_action_map, Test_Action.Jump, space_binding)
	under_test.input_action_bind(&input_action_map, Test_Action.Jump, enter_binding)

	//When
	found := under_test.input_action_unbind(&input_action_map, Test_Action.Jump, space_binding)

	//Then
	testing.expect(t, found, "unbind should find the matching binding")
	bindings := under_test.input_action_get_bindings(input_action_map, Test_Action.Jump)
	testing.expect(t, len(bindings) == 1, "Jump should have one binding left")
	testing.expect(t, bindings[0] == enter_binding, "remaining binding should be Enter")
}

@(test)
test_input_action_unbind_missing_binding_returns_false :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Jump, under_test.keyboard_binding(.Space))

	//When
	found := under_test.input_action_unbind(
		&input_action_map,
		Test_Action.Jump,
		under_test.keyboard_binding(.Enter),
	)

	//Then
	testing.expect(t, !found, "unbind should not find a non-matching binding")
}

@(test)
test_input_action_clear_bindings_removes_all :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
	under_test.input_action_bind(
		&input_action_map,
		Test_Action.Fire,
		under_test.gamepad_button_binding(0, .Right_Face_Down),
	)

	//When
	under_test.input_action_clear_bindings(&input_action_map, Test_Action.Fire)

	//Then
	testing.expect(
		t,
		len(under_test.input_action_get_bindings(input_action_map, Test_Action.Fire)) == 0,
		"Fire should have no bindings after clear",
	)
}

@(test)
test_input_action_is_held_returns_false_when_layer_blocked :: proc(t: ^testing.T) {
	//Given
	input_action_map: under_test.Input_Action_Map(Test_Action)
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(&input_action_map, Test_Action.Fire, under_test.keyboard_binding(.Space))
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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	under_test.input_action_bind(
		&input_action_map,
		Test_Action.Move_X,
		under_test.gamepad_axis_binding(0, .Left_Stick_X),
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
	under_test.input_action_map_init(&input_action_map)
	defer under_test.input_action_map_destroy(&input_action_map)

	input_manager: under_test.Input_Manager

	//When
	axis := under_test.input_action_axis(input_action_map, &input_manager, .Gameplay, Test_Action.Move_X)

	//Then
	testing.expect(t, axis == 0, "axis should be zero with no bindings")
}
