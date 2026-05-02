package engine

Scene :: struct {
	scene_map:    Scene_Map,
	bullet_pool:  Bullet_Pool,
    scene_init: proc(scene: ^Scene),
	scene_update: proc(scene: ^Scene, game_state: Game_State),
	scene_draw:   proc(scene: ^Scene, game_state: Game_State),
    scene_destroy: proc(scene: ^Scene),
}
