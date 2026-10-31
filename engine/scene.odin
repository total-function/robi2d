package engine

import "base:runtime"

Scene :: struct($Scene_Data: typeid) {
	scene_data:         Scene_Data,
	scene_init:         proc(scene_data: ^Scene_Data, allocator: runtime.Allocator),
	scene_update:       proc(scene_data: ^Scene_Data, game_state: ^Game_State),
	scene_fixed_update: proc(
		scene_data: ^Scene_Data,
		game_state: ^Game_State,
		fixed_delta_time: f32,
	),
	scene_draw:         proc(scene_data: ^Scene_Data, game_state: ^Game_State),
	scene_destroy:      proc(scene_data: ^Scene_Data), // non-memory cleanup only (sockets, GPU handles, file descriptors)
}
