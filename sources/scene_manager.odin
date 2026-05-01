package sources

Scene_Id :: enum {
    Test
}

Scene_Manager :: struct {
    current_scene: ^Scene,
    scenes: map[Scene_Id]Scene,
}

scene_manager_init :: proc(scene_manager: ^Scene_Manager) {
    scene_manager.scenes = make(map[Scene_Id]Scene)
}

scene_manager_add_scene :: proc(scene_manager: ^Scene_Manager, scene_id: Scene_Id, scene: Scene) {
    scene_manager.scenes[scene_id] = scene
}

scene_manager_update_scene :: proc(scene_manager: Scene_Manager) {
    scene_manager.current_scene.scene_update(scene_manager.current_scene)
}

scene_manager_draw_scene :: proc(scene_manager: Scene_Manager) {
    scene_manager.current_scene.scene_draw(scene_manager.current_scene^)
}

scene_manager_switch_scene_instant :: proc(scene_manager: ^Scene_Manager, scene_id: Scene_Id) {
    scene_manager.current_scene.scene_destroy(scene_manager.current_scene)
    scene_manager.current_scene = &scene_manager.scenes[scene_id]
    scene_manager.current_scene.scene_init(scene_manager.current_scene)
}

//TODO: delayed version that switches at the begining of a new update
scene_manager_switch_scene_delayed :: proc(scene_manager: ^Scene_Manager, scene_id: Scene_Id) {}

scene_manager_destroy :: proc(scene_manager: ^Scene_Manager) {
    for scene_id, &scene in scene_manager.scenes {
        scene.scene_destroy(&scene)
    }
    delete(scene_manager.scenes)
}