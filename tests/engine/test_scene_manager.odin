package tests_engine

import "base:runtime"
import "core:testing"

import under_test "../../engine"

Test_Scene_Id :: enum {
	A,
	B,
}

Test_Scene_Counter :: struct {
	inits:    int,
	updates:  int,
	draws:    int,
	destroys: int,
}

Test_Scene_Data_A :: struct {
	counter: ^Test_Scene_Counter,
}

Test_Scene_Data_B :: struct {
	counter: ^Test_Scene_Counter,
}

Test_Scenes_Data :: union {
	Test_Scene_Data_A,
	Test_Scene_Data_B,
}

test_scene_counter :: proc(scene_data: ^Test_Scenes_Data) -> ^Test_Scene_Counter {
	switch &data in scene_data {
	case Test_Scene_Data_A:
		return data.counter
	case Test_Scene_Data_B:
		return data.counter
	}
	return nil
}

test_scene_init :: proc(scene_data: ^Test_Scenes_Data, allocator: runtime.Allocator) {
	test_scene_counter(scene_data).inits += 1
}

test_scene_update :: proc(scene_data: ^Test_Scenes_Data, game_state: ^under_test.Game_State) {
	test_scene_counter(scene_data).updates += 1
}

test_scene_draw :: proc(scene_data: ^Test_Scenes_Data, game_state: ^under_test.Game_State) {
	test_scene_counter(scene_data).draws += 1
}

test_scene_destroy :: proc(scene_data: ^Test_Scenes_Data) {
	test_scene_counter(scene_data).destroys += 1
}

test_scene_create :: proc(counter: ^Test_Scene_Counter) -> under_test.Scene(Test_Scenes_Data) {
	return {
		scene_data = Test_Scene_Data_A{counter = counter},
		scene_init = test_scene_init,
		scene_update = test_scene_update,
		scene_draw = test_scene_draw,
		scene_destroy = test_scene_destroy,
	}
}

test_scene_manager_new :: proc(
) -> (
	manager: under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	game_state: ^under_test.Game_State,
	a: ^Test_Scene_Counter,
	b: ^Test_Scene_Counter,
) {
	a = new(Test_Scene_Counter)
	b = new(Test_Scene_Counter)
	under_test.scene_manager_init(&manager)
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(a))
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.B, test_scene_create(b))
	game_state = new(under_test.Game_State)
	under_test.arena_init(&game_state.scene_arena)
	return
}

test_scene_manager_cleanup :: proc(
	manager: ^under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	game_state: ^under_test.Game_State,
	a: ^Test_Scene_Counter,
	b: ^Test_Scene_Counter,
) {
	under_test.scene_manager_destroy(manager)
	test_scene_manager_teardown(game_state, a, b)
}

test_scene_manager_teardown :: proc(
	game_state: ^under_test.Game_State,
	a: ^Test_Scene_Counter,
	b: ^Test_Scene_Counter,
) {
	under_test.arena_destroy(&game_state.scene_arena)
	free(game_state)
	free(a)
	free(b)
}

test_scene_manager_is_scene :: proc(
	manager: ^under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	counter: ^Test_Scene_Counter,
) -> bool {
	return test_scene_counter(&manager.current_scene.scene_data) == counter
}

@(test)
test_switch_scene_delayed_does_not_switch_immediately :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, a), "current scene should still be A")
	testing.expect(t, manager.pending_scene != nil, "a switch should be pending")
	testing.expect_value(t, manager.pending_scene.?, Test_Scene_Id.B)
	testing.expect_value(t, b.inits, 0)
}

@(test)
test_switch_scene_delayed_processes_at_next_update :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//When
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, b), "current scene should now be B")
	testing.expect(t, manager.pending_scene == nil, "pending switch should be consumed")
	testing.expect_value(t, b.updates, 1)
}

@(test)
test_switch_scene_delayed_updates_new_scene_before_draw :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_update_scene(&manager, game_state)

	//When
	under_test.scene_manager_draw_scene(&manager, game_state)

	//Then
	testing.expect_value(t, b.updates, 1)
	testing.expect_value(t, b.draws, 1)
	testing.expect_value(t, a.updates, 0)
	testing.expect_value(t, a.draws, 0)
}

@(test)
test_switch_scene_instant_clears_pending :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, a),
		"pending switch should have been cancelled",
	)
	testing.expect(t, manager.pending_scene == nil, "pending switch should be cleared")
	testing.expect_value(t, b.inits, 0)
	testing.expect_value(t, a.updates, 1)
}

@(test)
test_switch_scene_delayed_last_request_wins :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.A)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, a), "last queued request should win")
	testing.expect_value(t, b.inits, 0)
}

@(test)
test_switch_scene_delayed_runs_lifecycle :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect_value(t, a.inits, 1)
	testing.expect_value(t, a.destroys, 1)
	testing.expect_value(t, b.inits, 1)
	testing.expect_value(t, b.updates, 1)
	testing.expect_value(t, b.destroys, 0)
}

@(test)
test_scene_manager_init_creates_empty_scene_map :: proc(t: ^testing.T) {
	//Given
	manager: under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data)
	under_test.scene_manager_init(&manager)
	defer delete(manager.scene_map)

	//Then
	testing.expect(t, manager.current_scene == nil, "no current scene should be set after init")
	testing.expect_value(t, len(manager.scene_map), 0)
}

@(test)
test_scene_manager_add_scene_registers_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, b),
		"added scene B should be switchable",
	)
	testing.expect_value(t, len(manager.scene_map), 2)
}

@(test)
test_scene_manager_add_scene_overwrites_existing :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	c := new(Test_Scene_Counter)
	defer free(c)

	//When
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(c))
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, c),
		"re-added scene should replace the old one",
	)
	testing.expect_value(t, len(manager.scene_map), 2)
	testing.expect_value(t, a.inits, 0)
}

@(test)
test_scene_manager_destroy_destroys_current_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_teardown(game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_destroy(&manager)

	//Then
	testing.expect_value(t, a.destroys, 1)
	testing.expect_value(t, b.destroys, 0)
}

@(test)
test_scene_manager_destroy_without_current_scene_is_safe :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_teardown(game_state, a, b)

	//When
	under_test.scene_manager_destroy(&manager)

	//Then
	testing.expect_value(t, a.destroys, 0)
	testing.expect_value(t, b.destroys, 0)
}

@(test)
test_scene_manager_switch_scene_instant_destroys_previous_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, b), "current scene should be B")
	testing.expect_value(t, a.inits, 1)
	testing.expect_value(t, a.destroys, 1)
	testing.expect_value(t, b.inits, 1)
	testing.expect_value(t, b.updates, 0)
}

@(test)
test_scene_manager_switch_scene_instant_same_scene_reinits :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//Then
	testing.expect_value(t, a.inits, 2)
	testing.expect_value(t, a.destroys, 1)
	testing.expect_value(t, a.updates, 0)
}

@(test)
test_scene_manager_update_scene_runs_current_scene_when_no_pending :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_update_scene(&manager, game_state)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect_value(t, a.updates, 2)
	testing.expect_value(t, b.updates, 0)
	testing.expect(t, manager.pending_scene == nil, "no switch should have been queued")
}

@(test)
test_scene_manager_draw_scene_runs_current_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state, a, b := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state, a, b)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_draw_scene(&manager, game_state)

	//Then
	testing.expect_value(t, a.draws, 1)
	testing.expect_value(t, b.draws, 0)
	testing.expect(t, manager.pending_scene == nil, "draw should not process pending switches")
}
