package engine

// SCENE_MANAGER_FIXED_DELTA_TIME is the default length of one fixed update step in seconds (1/60).
SCENE_MANAGER_FIXED_DELTA_TIME :: 1.0 / 60.0
// SCENE_MANAGER_MAX_FIXED_STEPS caps fixed update steps per frame. Extra time is dropped.
SCENE_MANAGER_MAX_FIXED_STEPS :: 5
// SCENE_MANAGER_MAX_FRAME_TIME caps the frame time fed to fixed updates in seconds (0.25).
SCENE_MANAGER_MAX_FRAME_TIME :: 0.25

// Scene_Manager stores scenes by id and runs the current scene.
// Scene_Id is the type used as the scene key. Scene_Data is shared by all scenes.
// Game_Data is the game's shared state. The manager passes one pointer to every
// callback and never reads it.
//
// Use:
//
//	Shop_Scene_Id :: enum {
//		Shop,
//	}
//	manager: engine.Scene_Manager(Shop_Scene_Id, Shop_Scene_Data, Game_Data)
//	engine.scene_manager_init(&manager, &game_data)
//	engine.scene_manager_add_scene(&manager, .Shop, shop_scene_create())
//	engine.scene_manager_switch_scene_instant(&manager, .Shop, &engine_state)
//
// See docs/recipes/scene.md for the scene value and its callbacks.
Scene_Manager :: struct($Scene_Id, $Scene_Data, $Game_Data: typeid) {
	// game_data is handed to every scene callback. It may be nil.
	game_data:          ^Game_Data,
	// current_scene points to the running scene in scene_map. It is nil before the first switch.
	current_scene:      ^Scene(Scene_Data, Game_Data),
	// current_scene_id is the key of the running scene. The pointer is refreshed
	// from it at every public entry, because adding a scene can rehash the map.
	current_scene_id:   Maybe(Scene_Id),
	// initializing_scene is set while scene_init runs. Adding a scene then would
	// move the data the init call is using.
	initializing_scene: bool,
	// scene_map holds registered scenes. scene_manager_add_scene overwrites an existing id.
	scene_map:          map[Scene_Id]Scene(Scene_Data, Game_Data),
	// pending_scene is a queued switch. nil means no switch is queued.
	pending_scene:      Maybe(Scene_Id),
	// fixed_delta_time is the length of one fixed update step in seconds.
	fixed_delta_time:   f32,
	// max_fixed_steps caps fixed update steps per frame.
	max_fixed_steps:    int,
	// fixed_accumulator holds unprocessed frame time in seconds.
	fixed_accumulator:  f32,
}

// Points current_scene at the scene map entry for current_scene_id. Call it at
// every public entry, because map growth moves the values.
@(private)
_scene_manager_refresh_current :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
) {
	if scene_id, has_scene := scene_manager.current_scene_id.?; has_scene {
		scene_manager.current_scene = &scene_manager.scene_map[scene_id]
	} else {
		scene_manager.current_scene = nil
	}
}

// `game_data` must outlive the scene manager. The manager passes it to every
// callback and never reads it.
// `allocator` must outlive the scene manager. Use the heap or a never-reset
// arena. Do not use `engine_state.scene_arena`: a scene switch resets it.
// It creates an empty scene map and uses the default fixed-step settings.
scene_manager_init :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	game_data: ^Game_Data,
	allocator := context.allocator,
) {
	scene_manager.game_data = game_data
	scene_manager.scene_map = make(map[Scene_Id]Scene(Scene_Data, Game_Data), allocator)
	scene_manager.fixed_delta_time = SCENE_MANAGER_FIXED_DELTA_TIME
	scene_manager.max_fixed_steps = SCENE_MANAGER_MAX_FIXED_STEPS
	scene_manager.current_scene = nil
	scene_manager.current_scene_id = nil
	scene_manager.pending_scene = nil
	scene_manager.fixed_accumulator = 0
	scene_manager.initializing_scene = false
}

// scene_manager_destroy destroys the current scene when one is set, then frees the scene map.
// It does not reset the scene arena.
scene_manager_destroy :: proc(scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data)) {
	_scene_manager_refresh_current(scene_manager)
	if scene_manager.current_scene != nil {
		scene_manager.current_scene.scene_destroy(
			&scene_manager.current_scene.scene_data,
			scene_manager.game_data,
		)
	}
	delete(scene_manager.scene_map)
	scene_manager.current_scene = nil
	scene_manager.current_scene_id = nil
	scene_manager.pending_scene = nil
	scene_manager.fixed_accumulator = 0
	scene_manager.initializing_scene = false
}

// scene_manager_add_scene registers scene under scene_id and replaces any scene with that id.
// The scene is not initialized until you switch to it. Do not call it from scene_init.
//
// Example:
//
//	scene_manager_add_scene(&manager, .Main, main_scene_create())
//
// See docs/recipes/scene.md for the scene value and the switch call.
scene_manager_add_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	scene_id: Scene_Id,
	scene: Scene(Scene_Data, Game_Data),
) {
	assert(
		!scene_manager.initializing_scene,
		"scene_manager_add_scene: cannot add a scene while scene_init runs",
	)
	scene_manager.scene_map[scene_id] = scene
}

// scene_manager_update_scene applies a pending switch, runs fixed updates, then runs scene_update.
// The manager must have a current scene.
scene_manager_update_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	engine_state: ^Engine_State,
) {
	_scene_manager_refresh_current(scene_manager)
	if scene_manager.pending_scene != nil {
		scene_id := scene_manager.pending_scene.?
		scene_manager_switch_scene_instant(scene_manager, scene_id, engine_state)
	}
	_scene_manager_run_fixed_updates(scene_manager, engine_state)
	scene_manager.current_scene.scene_update(
		&scene_manager.current_scene.scene_data,
		scene_manager.game_data,
		engine_state,
	)
}

@(private)
_scene_manager_run_fixed_updates :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	engine_state: ^Engine_State,
) {
	scene := scene_manager.current_scene
	engine_state.time.fixed_delta = scene_manager.fixed_delta_time
	engine_state.time.fixed_alpha = 0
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

	frame_time := clamp(engine_state.time.delta, 0, SCENE_MANAGER_MAX_FRAME_TIME)
	scene_manager.fixed_accumulator += frame_time
	steps := 0
	for scene_manager.fixed_accumulator >= scene_manager.fixed_delta_time &&
	    steps < scene_manager.max_fixed_steps {
		scene.scene_fixed_update(
			&scene.scene_data,
			scene_manager.game_data,
			engine_state,
			scene_manager.fixed_delta_time,
		)
		scene_manager.fixed_accumulator -= scene_manager.fixed_delta_time
		steps += 1
	}
	if steps == scene_manager.max_fixed_steps &&
	   scene_manager.fixed_accumulator >= scene_manager.fixed_delta_time {
		scene_manager.fixed_accumulator = 0
	}
	engine_state.time.fixed_alpha =
		scene_manager.fixed_accumulator / scene_manager.fixed_delta_time
}

// scene_manager_draw_scene runs scene_draw on the current scene.
// It ignores pending switches.
scene_manager_draw_scene :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	engine_state: ^Engine_State,
) {
	_scene_manager_refresh_current(scene_manager)
	scene_manager.current_scene.scene_draw(
		&scene_manager.current_scene.scene_data,
		scene_manager.game_data,
		engine_state,
	)
}

// scene_manager_switch_scene_instant destroys the current scene, resets engine_state.scene_arena,
// and switches to scene_id now. It asserts when scene_id is not registered.
// The new scene's scene_init runs with the scene arena.
scene_manager_switch_scene_instant :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	scene_id: Scene_Id,
	engine_state: ^Engine_State,
) {
	assert(
		scene_id in scene_manager.scene_map,
		"scene_manager_switch_scene_instant: unregistered scene id; call scene_manager_add_scene first",
	)
	scene_manager.pending_scene = nil
	_scene_manager_refresh_current(scene_manager)
	if scene_manager.current_scene != nil {
		scene_manager.current_scene.scene_destroy(
			&scene_manager.current_scene.scene_data,
			scene_manager.game_data,
		)
	}
	arena_reset(&engine_state.scene_arena)
	scene_manager.fixed_accumulator = 0
	engine_state.time.fixed_alpha = 0
	scene_manager.current_scene_id = scene_id
	_scene_manager_refresh_current(scene_manager)
	scene_manager.initializing_scene = true
	scene_manager.current_scene.scene_init(
		&scene_manager.current_scene.scene_data,
		scene_manager.game_data,
		arena_allocator(&engine_state.scene_arena),
	)
	scene_manager.initializing_scene = false
	// The map did not grow during init, but refresh anyway so the invariant is
	// kept in one place.
	_scene_manager_refresh_current(scene_manager)
}

// scene_manager_switch_scene_delayed queues a switch to scene_id for the next
// scene_manager_update_scene. A later call replaces the queued id.
scene_manager_switch_scene_delayed :: proc(
	scene_manager: ^Scene_Manager($Scene_Id, $Scene_Data, $Game_Data),
	scene_id: Scene_Id,
) {
	scene_manager.pending_scene = scene_id
}
