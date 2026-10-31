package engine

SCENE_MANAGER_FIXED_DELTA_TIME :: 1.0 / 60.0
SCENE_MANAGER_MAX_FIXED_STEPS :: 5
SCENE_MANAGER_MAX_FRAME_TIME :: 0.25

Scene_Manager :: struct($Scene_Id, $Scene_Data: typeid) {
	current_scene:     ^Scene(Scene_Data),
	scene_map:         map[Scene_Id]Scene(Scene_Data),
	pending_scene:     Maybe(Scene_Id),
	fixed_delta_time:  f32,
	max_fixed_steps:   int,
	fixed_accumulator: f32,
}

// `allocator` must outlive the scene manager. Use the heap or a never-reset
// arena. Do not use `game_state.scene_arena`: a scene switch resets it.
scene_manager_init :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	allocator := context.allocator,
) {
	scene_manager.scene_map = make(map[Scene_Id]Scene(Scene_Data), allocator)
	scene_manager.fixed_delta_time = SCENE_MANAGER_FIXED_DELTA_TIME
	scene_manager.max_fixed_steps = SCENE_MANAGER_MAX_FIXED_STEPS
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
	_scene_manager_run_fixed_updates(scene_manager, game_state)
	scene_manager.current_scene.scene_update(&scene_manager.current_scene.scene_data, game_state)
}

@(private)
_scene_manager_run_fixed_updates :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data),
	game_state: ^Game_State,
) {
	scene := scene_manager.current_scene
	game_state.fixed_delta_time = scene_manager.fixed_delta_time
	game_state.fixed_alpha = 0
	if scene.scene_fixed_update == nil {
		return
	}

	assert(
		scene_manager.fixed_delta_time > 0,
		"_scene_manager_run_fixed_updates: fixed_delta_time must be > 0",
	)
	assert(
		scene_manager.max_fixed_steps > 0,
		"_scene_manager_run_fixed_updates: max_fixed_steps must be > 0",
	)

	frame_time := clamp(game_state.delta_time, 0, SCENE_MANAGER_MAX_FRAME_TIME)
	scene_manager.fixed_accumulator += frame_time
	steps := 0
	for scene_manager.fixed_accumulator >= scene_manager.fixed_delta_time &&
	    steps < scene_manager.max_fixed_steps {
		scene.scene_fixed_update(&scene.scene_data, game_state, scene_manager.fixed_delta_time)
		scene_manager.fixed_accumulator -= scene_manager.fixed_delta_time
		steps += 1
	}
	if steps == scene_manager.max_fixed_steps &&
	   scene_manager.fixed_accumulator >= scene_manager.fixed_delta_time {
		scene_manager.fixed_accumulator = 0
	}
	game_state.fixed_alpha = scene_manager.fixed_accumulator / scene_manager.fixed_delta_time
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
	scene_manager.fixed_accumulator = 0
	game_state.fixed_alpha = 0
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
