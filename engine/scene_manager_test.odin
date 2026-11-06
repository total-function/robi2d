#+build !js
package engine

import "base:runtime"
import "core:testing"

Test_Scene_Id :: enum {
	A,
	B,
}

Test_Game_Data :: struct {
	value: int,
}

Test_Scene_Counter :: struct {
	inits:         int,
	fixed_updates: int,
	updates:       int,
	draws:         int,
	destroys:      int,
	// game_data is the pointer the last update callback received.
	game_data:     ^Test_Game_Data,
}

// test_game_data serves the shared helper manager. Callbacks only read it.
test_game_data: Test_Game_Data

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

test_scene_init :: proc(
	scene_data: ^Test_Scenes_Data,
	game_data: ^Test_Game_Data,
	allocator: runtime.Allocator,
) {
	test_scene_alloc_counter(scene_data, allocator)
	test_scene_counter(scene_data).inits += 1
}

test_scene_fixed_update :: proc(
	scene_data: ^Test_Scenes_Data,
	game_data: ^Test_Game_Data,
	engine_state: ^Engine_State,
	fixed_delta_time: f32,
) {
	test_scene_counter(scene_data).fixed_updates += 1
}

test_scene_update :: proc(
	scene_data: ^Test_Scenes_Data,
	game_data: ^Test_Game_Data,
	engine_state: ^Engine_State,
) {
	counter := test_scene_counter(scene_data)
	counter.updates += 1
	counter.game_data = game_data
}

test_scene_draw :: proc(
	scene_data: ^Test_Scenes_Data,
	game_data: ^Test_Game_Data,
	engine_state: ^Engine_State,
) {
	test_scene_counter(scene_data).draws += 1
}

test_scene_destroy :: proc(scene_data: ^Test_Scenes_Data, game_data: ^Test_Game_Data) {
	test_scene_counter(scene_data).destroys += 1
}

test_scene_create :: proc(scene_id: Test_Scene_Id) -> Scene(Test_Scenes_Data, Test_Game_Data) {
	switch scene_id {
	case .A:
		return {
			scene_data = Test_Scene_Data_A{},
			scene_init = test_scene_init,
			scene_update = test_scene_update,
			scene_fixed_update = test_scene_fixed_update,
			scene_draw = test_scene_draw,
			scene_destroy = test_scene_destroy,
		}
	case .B:
		return {
			scene_data = Test_Scene_Data_B{},
			scene_init = test_scene_init,
			scene_update = test_scene_update,
			scene_fixed_update = test_scene_fixed_update,
			scene_draw = test_scene_draw,
			scene_destroy = test_scene_destroy,
		}
	}
	return {}
}

test_scene_manager_new :: proc(
) -> (
	manager: Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data),
	engine_state: ^Engine_State,
) {
	scene_manager_init(&manager, &test_game_data)
	scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(.A))
	scene_manager_add_scene(&manager, Test_Scene_Id.B, test_scene_create(.B))
	engine_state = new(Engine_State)
	arena_init(&engine_state.scene_arena)
	return manager, engine_state
}

test_scene_manager_cleanup :: proc(
	manager: ^Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data),
	engine_state: ^Engine_State,
) {
	scene_manager_destroy(manager)
	test_scene_manager_teardown(engine_state)
}

test_scene_manager_teardown :: proc(engine_state: ^Engine_State) {
	arena_destroy(&engine_state.scene_arena)
	free(engine_state)
}

test_scene_manager_counter :: proc(
	manager: ^Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data),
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
	manager: ^Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data),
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
scene_manager_init_creates_empty_scene_map :: proc(t: ^testing.T) {
	// Given
	// When
	manager: Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data)
	scene_manager_init(&manager, &test_game_data)
	defer delete(manager.scene_map)

	// Then
	testing.expect(t, manager.current_scene == nil, "no current scene should be set after init")
	testing.expect_value(t, len(manager.scene_map), 0)
}

@(test)
scene_manager_passes_game_data_to_scene_callbacks :: proc(t: ^testing.T) {
	// Given a manager with its own game data
	game_data := Test_Game_Data {
		value = 7,
	}
	manager: Scene_Manager(Test_Scene_Id, Test_Scenes_Data, Test_Game_Data)
	scene_manager_init(&manager, &game_data)
	defer delete(manager.scene_map)
	scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(.A))
	engine_state := new(Engine_State)
	arena_init(&engine_state.scene_arena)
	defer {
		arena_destroy(&engine_state.scene_arena)
		free(engine_state)
	}

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_update_scene(&manager, engine_state)

	// Then the update callback received the same pointer
	counter := test_scene_manager_counter(&manager, .A)
	testing.expect(t, counter.game_data == &game_data, "expected the manager's game data pointer")
	testing.expect_value(t, counter.game_data.value, 7)
}

@(test)
scene_manager_add_scene_registers_scene :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, engine_state)

	// Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, .B),
		"added scene B should be switchable",
	)
	testing.expect_value(t, len(manager.scene_map), 2)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
}

@(test)
scene_manager_add_scene_overwrites_existing :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, engine_state)

	// When
	scene_manager_add_scene(&manager, Test_Scene_Id.A, test_scene_create(.A))

	// Then
	testing.expect_value(t, len(manager.scene_map), 2)
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .A) == nil,
		"re-added scene should be uninitialized until switched to",
	)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// Then
	testing.expect(
		t,
		test_scene_manager_is_scene(&manager, .A),
		"re-added scene should be switchable",
	)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
}

@(test)
scene_manager_destroy_destroys_current_scene :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_teardown(engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	counter := test_scene_manager_counter(&manager, .A)

	// When
	scene_manager_destroy(&manager)

	// Then
	testing.expect_value(t, counter.destroys, 1)
}

@(test)
scene_manager_destroy_without_current_scene_is_safe :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_teardown(engine_state)

	// When
	scene_manager_destroy(&manager)

	// Then
	testing.expect(t, true, "destroy with no current scene should not crash")
}

@(test)
scene_manager_switch_scene_instant_destroys_previous_scene :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, engine_state)

	// Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should be B")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 0)
}

@(test)
scene_manager_switch_scene_instant_same_scene_reinits :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .A), "current scene should be A")
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 0)
}

@(test)
scene_manager_update_scene_runs_current_scene_when_no_pending :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_update_scene(&manager, engine_state)
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 2)
	testing.expect(t, manager.pending_scene == nil, "no switch should have been queued")
}

@(test)
scene_manager_draw_scene_runs_current_scene :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_draw_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).draws, 1)
	testing.expect(t, manager.pending_scene == nil, "draw should not process pending switches")
}

@(test)
switch_scene_delayed_does_not_switch_immediately :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	// Then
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
switch_scene_delayed_processes_at_next_update :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should now be B")
	testing.expect(t, manager.pending_scene == nil, "pending switch should be consumed")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
}

@(test)
switch_scene_delayed_updates_new_scene_before_draw :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	scene_manager_update_scene(&manager, engine_state)

	// When
	scene_manager_draw_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).draws, 1)
}

@(test)
switch_scene_instant_clears_pending :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene_manager_update_scene(&manager, engine_state)

	// Then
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
switch_scene_delayed_last_request_wins :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.A)
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .A), "last queued request should win")
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).inits, 1)
	testing.expect(
		t,
		test_scene_manager_counter(&manager, .B) == nil,
		"scene B should never have been initialized",
	)
}

@(test)
switch_scene_delayed_runs_lifecycle :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_switch_scene_delayed(&manager, Test_Scene_Id.B)
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect(t, test_scene_manager_is_scene(&manager, .B), "current scene should be B")
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).inits, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).updates, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).destroys, 0)
}

@(test)
scene_manager_fixed_update_runs_one_step_for_one_step_of_time :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	engine_state.time.delta = manager.fixed_delta_time

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).fixed_updates, 1)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 1)
	testing.expectf(
		t,
		abs(engine_state.time.fixed_alpha) < 0.001,
		"fixed_alpha should be near 0, got %v",
		engine_state.time.fixed_alpha,
	)
}

@(test)
scene_manager_fixed_update_keeps_remainder_between_frames :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	engine_state.time.delta = manager.fixed_delta_time / 2

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).fixed_updates, 0)
	testing.expectf(
		t,
		abs(engine_state.time.fixed_alpha - 0.5) < 0.001,
		"fixed_alpha should be near 0.5, got %v",
		engine_state.time.fixed_alpha,
	)
}

@(test)
scene_manager_fixed_update_runs_multiple_steps_for_one_frame :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	engine_state.time.delta = manager.fixed_delta_time * 3

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).fixed_updates, 3)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 1)
}

@(test)
scene_manager_fixed_update_drops_time_at_the_step_cap :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	engine_state.time.delta = 1

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(
		t,
		test_scene_manager_counter(&manager, .A).fixed_updates,
		manager.max_fixed_steps,
	)
	testing.expect_value(t, manager.fixed_accumulator, f32(0))
	testing.expect_value(t, engine_state.time.fixed_alpha, f32(0))
}

@(test)
scene_manager_fixed_update_skips_a_scene_without_a_hook :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	scene := &manager.scene_map[Test_Scene_Id.A]
	scene.scene_fixed_update = nil
	engine_state.time.delta = 1

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).fixed_updates, 0)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 1)
	testing.expect_value(t, manager.fixed_accumulator, f32(0))
	testing.expect_value(t, engine_state.time.fixed_delta, manager.fixed_delta_time)
	testing.expect_value(t, engine_state.time.fixed_alpha, f32(0))
}

@(test)
scene_manager_switch_resets_the_fixed_accumulator :: proc(t: ^testing.T) {
	// Given
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	engine_state.time.delta = manager.fixed_delta_time / 2
	scene_manager_update_scene(&manager, engine_state)

	// When
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.B, engine_state)
	engine_state.time.delta = manager.fixed_delta_time
	scene_manager_update_scene(&manager, engine_state)

	// Then
	testing.expect_value(t, test_scene_manager_counter(&manager, .B).fixed_updates, 1)
}

@(test)
scene_manager_update_resolves_the_current_scene_from_its_id :: proc(t: ^testing.T) {
	// Given a running scene and a lost pointer, as a map rehash would leave it
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_cleanup(&manager, engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)
	manager.current_scene = nil

	// When
	scene_manager_update_scene(&manager, engine_state)

	// Then update runs the scene named by current_scene_id
	testing.expect_value(t, manager.current_scene_id.?, Test_Scene_Id.A)
	testing.expect_value(t, test_scene_manager_counter(&manager, .A).updates, 1)
}

@(test)
scene_manager_destroy_resets_the_manager_fields :: proc(t: ^testing.T) {
	// Given a running scene
	manager, engine_state := test_scene_manager_new()
	defer test_scene_manager_teardown(engine_state)
	scene_manager_switch_scene_instant(&manager, Test_Scene_Id.A, engine_state)

	// When
	scene_manager_destroy(&manager)

	// Then the manager holds no pointer into the freed map
	testing.expect_value(t, manager.current_scene, nil)
	testing.expect(t, manager.current_scene_id == nil, "expected the scene id to clear")
	testing.expect(t, manager.pending_scene == nil, "expected the pending switch to clear")
	testing.expect_value(t, manager.fixed_accumulator, f32(0))
}
