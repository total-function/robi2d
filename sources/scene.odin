package sources

Scene :: struct {
    scene_map: Scene_Map,
    bullet_pool: Bullet_Pool,
}

scene_update :: proc(scene: ^Scene) {}

scene_draw :: proc(scene: Scene) {}
