package engine

import "base:runtime"

// Scene bundles scene state with its lifecycle callbacks.
// Scene_Data is the type of scene_data and must match every callback.
// Game_Data is the game's shared state type. The manager passes the same
// pointer to every callback and never reads what it points at.
Scene :: struct($Scene_Data: typeid, $Game_Data: typeid) {
	// scene_data holds the state for this scene.
	scene_data:         Scene_Data,
	// scene_init runs on every switch into this scene. Allocate from allocator.
	scene_init:         proc(
		scene_data: ^Scene_Data,
		game_data: ^Game_Data,
		allocator: runtime.Allocator,
	),
	// scene_update runs once per frame while this scene is current.
	scene_update:       proc(
		scene_data: ^Scene_Data,
		game_data: ^Game_Data,
		engine_state: ^Engine_State,
	),
	// scene_fixed_update runs at fixed_delta_time intervals.
	// The manager skips this callback when it is nil.
	scene_fixed_update: proc(
		scene_data: ^Scene_Data,
		game_data: ^Game_Data,
		engine_state: ^Engine_State,
		fixed_delta_time: f32,
	),
	// scene_draw runs once per frame after scene_update.
	scene_draw:         proc(
		scene_data: ^Scene_Data,
		game_data: ^Game_Data,
		engine_state: ^Engine_State,
	),
	// scene_destroy runs when the scene is replaced or the manager is destroyed.
	// Release non-memory resources only (sockets, GPU handles, file descriptors).
	scene_destroy:      proc(scene_data: ^Scene_Data, game_data: ^Game_Data),
}
