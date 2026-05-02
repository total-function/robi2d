package engine

Scene_Manager :: struct {
	current_scene: ^Scene,
	scene_map:     map[string]Scene,
}

scene_manager_init :: proc(scene_manager: ^Scene_Manager) {
	scene_manager.scene_map = make(map[string]Scene)
}

scene_manager_add_scene :: proc(scene_manager: ^Scene_Manager, scene_id: string, scene: Scene) {
	scene_manager.scene_map[scene_id] = scene
}

scene_manager_update_scene :: proc(scene_manager: Scene_Manager, game_state: Game_State) {
	scene_manager.current_scene.scene_update(scene_manager.current_scene, game_state)
}

scene_manager_draw_scene :: proc(scene_manager: Scene_Manager, game_state: Game_State) {
	scene_manager.current_scene.scene_draw(scene_manager.current_scene^, game_state)
}

scene_manager_switch_scene_instant :: proc(scene_manager: ^Scene_Manager, scene_id: string) {
	if scene_manager.current_scene != nil {
		scene_manager.current_scene.scene_destroy(scene_manager.current_scene)
	}
	scene_manager.current_scene = &scene_manager.scene_map[scene_id]
	scene_manager.current_scene.scene_init(scene_manager.current_scene)
}

//TODO: delayed version that switches at the begining of a new update
//scene_manager_switch_scene_delayed :: proc(scene_manager: ^Scene_Manager, scene_id: string) {}

scene_manager_destroy :: proc(scene_manager: ^Scene_Manager) {
	for scene_id, &scene in scene_manager.scene_map {
		scene.scene_destroy(&scene)
	}
	delete(scene_manager.scene_map)
}
