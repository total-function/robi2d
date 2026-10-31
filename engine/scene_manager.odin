package engine

Scene_Manager :: struct($Scene_Id, $Scene_Data: typeid) {
	current_scene: ^Scene(Scene_Data),
	scene_map:     map[Scene_Id]Scene(Scene_Data),
	pending_scene: Maybe(Scene_Id),
}

// `allocator` must outlive the scene manager. Use the heap or a never-reset
// arena. Do not use `game_state.scene_arena`: a scene switch resets it.
scene_manager_init :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	allocator := context.allocator,
) {
	scene_manager.scene_map = make(map[Scene_Id]Scene(Scene_Data), allocator)
}

scene_manager_destroy :: proc(scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data)) {
	if scene_manager.current_scene != nil {
		scene_manager.current_scene.scene_destroy(&scene_manager.current_scene.scene_data)
	}
	delete(scene_manager.scene_map)
}

scene_manager_add_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	scene_id: Scene_Id,
	scene: Scene(Scene_Data),
) {
	scene_manager.scene_map[scene_id] = scene
}

scene_manager_update_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	game_state: ^Game_State,
) {
	if scene_manager.pending_scene != nil {
		scene_id := scene_manager.pending_scene.?
		scene_manager_switch_scene_instant(scene_manager, scene_id, game_state)
	}
	scene_manager.current_scene.scene_update(&scene_manager.current_scene.scene_data, game_state)
}

scene_manager_draw_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	game_state: ^Game_State,
) {
	scene_manager.current_scene.scene_draw(&scene_manager.current_scene.scene_data, game_state)
}

scene_manager_switch_scene_instant :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	scene_id: Scene_Id,
	game_state: ^Game_State,
) {
	assert(
		scene_id in scene_manager.scene_map,
		"scene_manager_switch_scene_instant: unregistered scene id",
	)
	scene_manager.pending_scene = nil
	if scene_manager.current_scene != nil {
		scene_manager.current_scene.scene_destroy(&scene_manager.current_scene.scene_data)
	}
	arena_reset(&game_state.scene_arena)
	scene_manager.current_scene = &scene_manager.scene_map[scene_id]
	scene_manager.current_scene.scene_init(
		&scene_manager.current_scene.scene_data,
		arena_allocator(&game_state.scene_arena),
	)
}

scene_manager_switch_scene_delayed :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	scene_id: Scene_Id,
) {
	scene_manager.pending_scene = scene_id
}
