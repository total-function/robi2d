#+build !js
package game_test

import "../../engine"
import "core:testing"

@(test)
game_repro_round_trips_and_reloads_into_the_same_scene :: proc(t: ^testing.T) {
	// Given a scene manager with Start and End scenes registered and active in End
	data: Game_Data
	state := new(engine.Engine_State)
	defer free(state)
	engine.arena_init(&state.scene_arena)
	defer engine.arena_destroy(&state.scene_arena)
	engine.scene_manager_init(&data.scene_manager, &data)
	defer engine.scene_manager_destroy(&data.scene_manager)
	engine.scene_manager_add_scene(&data.scene_manager, .Start, start_scene_create())
	engine.scene_manager_add_scene(&data.scene_manager, .End, end_scene_create())
	engine.scene_manager_switch_scene_instant(&data.scene_manager, .End, state)

	state.camera.target = {140, -90}
	state.camera.zoom = 1.75
	state.camera.rotation = 0.25
	state.camera.mode = .Interactive
	data.post_process_enabled = false

	// When the repro state is collected, encoded, decoded, and applied after switching away
	captured := game_repro_collect(&data, state)
	bytes, encode_err := engine.save_encode(captured, REPRO_VERSION, context.temp_allocator)
	defer delete(bytes, context.temp_allocator)
	testing.expect(t, engine.save_error_ok(encode_err))

	engine.scene_manager_switch_scene_instant(&data.scene_manager, .Start, state)
	state.camera.target = {}
	state.camera.zoom = 1
	state.camera.rotation = 0
	state.camera.mode = .Static
	data.post_process_enabled = true

	decoded: Game_Repro_State
	version, decode_err := engine.save_decode(
		bytes,
		&decoded,
		REPRO_VERSION,
		context.temp_allocator,
	)
	testing.expect(t, engine.save_error_ok(decode_err))
	testing.expect_value(t, version, u32(REPRO_VERSION))
	game_repro_apply(decoded, &data, state)

	// Then the manager reloads into the saved scene with the saved camera and shared state
	active_id, found := data.scene_manager.current_scene_id.?
	testing.expect_value(t, found, true)
	testing.expect_value(t, active_id, Game_Scene_Id.End)
	testing.expect_value(t, state.camera.target, engine.Vec2{140, -90})
	testing.expect_value(t, state.camera.zoom, f32(1.75))
	testing.expect_value(t, state.camera.rotation, f32(0.25))
	testing.expect_value(t, state.camera.mode, engine.Camera_Mode.Interactive)
	testing.expect_value(t, data.post_process_enabled, false)
}
