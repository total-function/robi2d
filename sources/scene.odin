package sources

// TODO: Can we make this into a generic datastrcture?
Scene :: struct {
	scene_map:    Scene_Map,
	bullet_pool:  Bullet_Pool,
    scene_init: proc(scene: ^Scene),
	scene_update: proc(scene: ^Scene),
	scene_draw:   proc(scene: Scene),
    scene_destroy: proc(scene: ^Scene),
}
