package tests_unit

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

test_scene_alloc_counter :: proc(scene_data: ^Test_Scenes_Data, allocator: runtime.Allocator) {
	switch &data in scene_data {
	case Test_Scene_Data_A:
		data.counter = new(Test_Scene_Counter, allocator)
	case Test_Scene_Data_B:
		data.counter = new(Test_Scene_Counter, allocator)
	}
}

test_scene_init :: proc(scene_data: ^Test_Scenes_Data, allocator: runtime.Allocator) {
	test_scene_alloc_counter(scene_data, allocator)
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

test_scene_create :: proc(scene_id: Test_Scene_Id) -> under_test.Scene(Test_Scenes_Data) {
	switch scene_id {
	case .A:
		return {
			scene_data = Test_Scene_Data_A{},
			scene_init = test_scene_init,
			scene_update = test_scene_update,
			scene_draw = test_scene_draw,
			scene_destroy = test_scene_destroy,
		}
	case .B:
		return {
			scene_data = Test_Scene_Data_B{},
			scene_init = test_scene_init,
			scene_update = test_scene_update,
			scene_draw = test_scene_draw,
			scene_destroy = test_scene_destroy,
		}
	}
	return {}
}

test_scene_manager_new :: proc(
) -> (
	manager: under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	game_state: ^under_test.Game_State,
) {
	under_test.scene_manager_init(&manager)
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(.A))
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.B, test_scene_create(.B))
	game_state = new(under_test.Game_State)
	under_test.arena_init(&game_state.scene_arena)
	return manager, game_state
}

test_scene_manager_cleanup :: proc(
	manager: ^under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	game_state: ^under_test.Game_State,
) {
	under_test.scene_manager_destroy(manager)
	test_scene_manager_teardown(game_state)
}

test_scene_manager_teardown :: proc(game_state: ^under_test.Game_State) {
	under_test.arena_destroy(&game_state.scene_arena)
	free(game_state)
}

test_scene_manager_counter :: proc(
	manager: ^under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	scene_id: Test_Scene_Id,
) -> ^Test_Scene_Counter {
	switch scene_id {
	case .A:
		return manager.scene_map[Test_Scene_Id.A].scene_data.(Test_Scene_Data_A).counter
	case .B:
		return manager.scene_map[Test_Scene_Id.B].scene_data.(Test_Scene_Data_B).counter
	}
	return nil
}

test_scene_manager_is_scene :: proc(
	manager: ^under_test.Scene_Manager(Test_Scene_Id, Test_Scenes_Data),
	scene_id: Test_Scene_Id,
) -> bool {
	switch scene_id {
	case .A:
		_, ok := manager.current_scene.scene_data.(Test_Scene_Data_A)
		return ok
	case .B:
		_, ok := manager.current_scene.scene_data.(Test_Scene_Data_B)
		return ok
	}
	return false
}

@(test)
test_scene_manager_init_creates_empty_scene_map :: proc(t: ^testing.T) {
	//Given
	//When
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
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, .B),
		"added scene B should be switchable",
	)
	testing.expect_value(t, len(manager.scene_map), 2)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
}

@(test)
test_scene_manager_add_scene_overwrites_existing :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, game_state)

	//When
	under_test.scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(.A))

	//Then
	testing.expect_value(t, len(manager.scene_map), 2)
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .A) == nil,
		"re-added scene should be uninitialized until switched to",
	)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, .A),
		"re-added scene should be switchable",
	)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
}

@(test)
test_scene_manager_destroy_destroys_current_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_teardown(game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	counter := test_scene_manager_counter(&manager, .A)

	//When
	under_test.scene_manager_destroy(&manager)

	//Then
	testing.expect_value(t, counter.destroys, 1)
}

@(test)
test_scene_manager_destroy_without_current_scene_is_safe :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_teardown(game_state)

	//When
	under_test.scene_manager_destroy(&manager)

	//Then
	testing.expect(t, true, "destroy with no current scene should not crash")
}

@(test)
test_scene_manager_switch_scene_instant_destroys_previous_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should be B")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 0)
}

@(test)
test_scene_manager_switch_scene_instant_same_scene_reinits :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .A), "current scene should be A")
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 0)
}

@(test)
test_scene_manager_update_scene_runs_current_scene_when_no_pending :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_update_scene(&manager, game_state)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 2)
	testing.expect(t, manager.pending_scene == nil, "no switch should have been queued")
}

@(test)
test_scene_manager_draw_scene_runs_current_scene :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_draw_scene(&manager, game_state)

	//Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).draws, 1)
	testing.expect(t, manager.pending_scene == nil, "draw should not process pending switches")
}

@(test)
test_switch_scene_delayed_does_not_switch_immediately :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .A), "current scene should still be A")
	testing.expect(t, manager.pending_scene != nil, "a switch should be pending")
	testing.expect_value(t, manager.pending_scene.?, Test_Scene_Id.B)
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .B) == nil,
		"scene B should not be initialized yet",
	)
}

@(test)
test_switch_scene_delayed_processes_at_next_update :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//When
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should now be B")
	testing.expect(t, manager.pending_scene == nil, "pending switch should be consumed")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
}

@(test)
test_switch_scene_delayed_updates_new_scene_before_draw :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_update_scene(&manager, game_state)

	//When
	under_test.scene_manager_draw_scene(&manager, game_state)

	//Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).draws, 1)
}

@(test)
test_switch_scene_instant_clears_pending :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	//When
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, .A),
		"pending switch should have been cancelled",
	)
	testing.expect(t, manager.pending_scene == nil, "pending switch should be cleared")
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .B) == nil,
		"scene B should never have been initialized",
	)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 1)
}

@(test)
test_switch_scene_delayed_last_request_wins :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.A)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .A), "last queued request should win")
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .B) == nil,
		"scene B should never have been initialized",
	)
}

@(test)
test_switch_scene_delayed_runs_lifecycle :: proc(t: ^testing.T) {
	//Given
	manager, game_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, game_state)
	under_test.scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, game_state)

	//When
	under_test.scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	under_test.scene_manager_update_scene(&manager, game_state)

	//Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should be B")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).destroys, 0)
}
