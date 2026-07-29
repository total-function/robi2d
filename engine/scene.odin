package engine

import "base:runtime"

Scene :: struct($Scene_Data: typeid) {
	scene_data:    Scene_Data,
	scene_init:    proc(scene: ^Scene_Data, allocator: runtime.Allocator),
	scene_update:  proc(scene: ^Scene_Data, game_state: ^Game_State),
	scene_draw:    proc(scene: ^Scene_Data, game_state: ^Game_State),
	scene_destroy: proc(scene: ^Scene_Data),
}
