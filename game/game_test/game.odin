package game_test

import "../../engine"
import "../../engine_runtime"
import "core:fmt"

GAME_DEFAULT_SCREEN_WIDTH :: 1280
GAME_DEFAULT_SCREEN_HEIGHT :: 720
GAME_DEFAULT_SCREEN_CLEAR_COLOR :: engine.COLOR_DARK_GRAY

GAME_DEFAULT_WINDOW_TITLE :: "Test Game!"
GAME_DEFAULT_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "../../assets/game_test/pack/sprites/atlas.png"
GAME_TEXTURE_ATLAS_DESCRIPTOR_RELATIVE_FILE_PATH :: "../../assets/game_test/pack/sprites/atlas.json"

Game_Scene_Id :: enum {
	Start,
	World,
	Test,
	Physics,
	End,
}

Game_Scene_Data :: union {
	Start_Scene_Data,
	World_Scene_Data,
	Test_Scene_Data,
	Physics_Scene_Data,
	End_Scene_Data,
}

Game_Action :: enum {
	Fire,
	Quit,
}

// GAME_SCENE_FADE_DURATION is the length of each half of a scene transition in seconds.
GAME_SCENE_FADE_DURATION :: 0.35

// Scene_Transition_Phase is the stage of a fade-out, switch, fade-in sequence.
Scene_Transition_Phase :: enum {
	// None means no transition is running.
	None,
	// Fade_Out darkens the current scene before the switch.
	Fade_Out,
	// Fade_In clears the new scene after the switch.
	Fade_In,
}

// Game_Data holds the demo's shared game data. It outlives every scene. The
// scene manager passes it to every callback, and the engine never reads it.
Game_Data :: struct {
	texture_atlas:           engine.Texture_Atlas,
	scene_manager:           engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data, Game_Data),
	action_map:              engine.Input_Action_Map(Game_Action),
	world_action_map:        engine.Input_Action_Map(World_Action),
	quit_requested:          bool,
	music_bus:               engine.Audio_Bus,
	sfx_bus:                 engine.Audio_Bus,
	post_process:            engine.Post_Process,
	post_process_enabled:    bool,
	// scene_fade darkens the frame during a scene transition.
	scene_fade:              engine.Fade,
	// scene_transition_phase is the current stage of the transition.
	scene_transition_phase:  Scene_Transition_Phase,
	// scene_transition_target is the scene to switch to at full black.
	scene_transition_target: Game_Scene_Id,
	// debug_watches holds values registered by scenes for the Debug overlay.
	debug_watches:           engine.Debug_Watch_List,
}

// SCREENSHOT_SEQUENCE_FRAMES is the default number of frames captured when an
// F3 GIF capture is triggered (150 frames at 30 FPS = 5 seconds of gameplay).
SCREENSHOT_SEQUENCE_FRAMES :: 150
// SCREENSHOT_GIF_FPS is the playback frame rate written into captured GIFs.
SCREENSHOT_GIF_FPS :: 30
// SCREENSHOT_GIF_STRIDE samples every 2nd 60 Hz frame to match 30 FPS playback
// and halve backbuffer readback stalls.
SCREENSHOT_GIF_STRIDE :: 2

screenshot_args: engine.Screenshot_Args
screenshot_frame: int
screenshot_captured_frames: int
screenshot_done: bool
screenshot_cli_gif: engine.Gif_Recorder
screenshot_key_count: int
screenshot_key_pending: bool
screenshot_sequence_index: int
screenshot_sequence_remaining: int
screenshot_sequence_tick: int
screenshot_sequence_saving: bool
screenshot_sequence_gif: engine.Gif_Recorder

engine_state: engine.Engine_State
game_data: Game_Data = {
	post_process_enabled = true,
}

// game_scene_transition_start fades the frame to black, then queues target for
// an instant switch at full black, then fades the new scene in. A transition
// that is already running is left alone.
game_scene_transition_start :: proc(data: ^Game_Data, target: Game_Scene_Id) {
	if data.scene_transition_phase != .None {
		return
	}
	data.scene_transition_target = target
	data.scene_transition_phase = .Fade_Out
	engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 0, 1, GAME_SCENE_FADE_DURATION)
}

// game_scene_transition_update advances the fade and switches the scene when
// the fade-out finishes. Call it before the scene update.
game_scene_transition_update :: proc(data: ^Game_Data, engine_state: ^engine.Engine_State) {
	switch data.scene_transition_phase {
	case .None:
		return
	case .Fade_Out:
		engine.fade_update(&data.scene_fade, engine_state.time.delta)
		if engine.fade_finished(data.scene_fade) {
			engine.scene_manager_switch_scene_instant(
				&data.scene_manager,
				data.scene_transition_target,
				engine_state,
			)
			data.scene_transition_phase = .Fade_In
			engine.fade_start(&data.scene_fade, engine.COLOR_BLACK, 1, 0, GAME_SCENE_FADE_DURATION)
		}
	case .Fade_In:
		engine.fade_update(&data.scene_fade, engine_state.time.delta)
		if engine.fade_finished(data.scene_fade) {
			data.scene_transition_phase = .None
		}
	}
}

// game_screenshot_key_poll queues an F2 screenshot or an F3 animated GIF. It
// runs in the game loop, so the shortcuts work in every scene.
game_screenshot_key_poll :: proc(engine_state: ^engine.Engine_State) {
	for event in engine_state.input_manager.events {
		#partial switch event_variant in event {
		case engine.Event_Key_Went_Down:
			if event_variant.key == engine.Keyboard_Key.F2 {
				screenshot_key_pending = true
			} else if event_variant.key == engine.Keyboard_Key.F3 &&
			   screenshot_sequence_remaining == 0 &&
			   !screenshot_sequence_saving {
				screenshot_sequence_index += 1
				screenshot_sequence_remaining = SCREENSHOT_SEQUENCE_FRAMES
				screenshot_sequence_tick = 0
				engine.gif_recorder_destroy(&screenshot_sequence_gif)
				path := fmt.tprintf("shots/capture_%d.gif", screenshot_sequence_index)
				engine.logger_infof(
					"gif capture: recording %d frames to %s",
					SCREENSHOT_SEQUENCE_FRAMES,
					path,
				)
				engine.ui_toast(
					&engine_state.ui.ctx,
					fmt.tprintf("Recording %s...", path),
					.EXPANDED,
					120,
				)
			}
		}
	}
}

// game_screenshot_key_capture writes the pending F2 screenshot, samples the
// next 30 Hz frame in an F3 animated GIF, and polls the background GIF writer.
// Call it after drawing and before present.
game_screenshot_key_capture :: proc(engine_state: ^engine.Engine_State) {
	if screenshot_sequence_saving {
		status := engine.gif_recorder_poll_async(&screenshot_sequence_gif)
		if status == .Succeeded || status == .Failed {
			screenshot_sequence_saving = false
			path := fmt.tprintf("shots/capture_%d.gif", screenshot_sequence_index)
			engine.gif_recorder_destroy(&screenshot_sequence_gif)
			if status == .Succeeded {
				engine.logger_infof(
					"gif capture: wrote %d frames to %s",
					SCREENSHOT_SEQUENCE_FRAMES,
					path,
				)
				engine.ui_toast(
					&engine_state.ui.ctx,
					fmt.tprintf("Saved %s (%d frames)", path, SCREENSHOT_SEQUENCE_FRAMES),
					.CHECK,
					180,
				)
			} else {
				engine.logger_errorf("gif capture: failed to write %s", path)
				engine.ui_toast(
					&engine_state.ui.ctx,
					fmt.tprintf("gif write failed: %s", path),
					.CLOSE,
					240,
				)
			}
		}
	}

	if screenshot_key_pending {
		screenshot_key_pending = false
		screenshot_key_count += 1
		path := fmt.tprintf("shots/screenshot_%d.png", screenshot_key_count)

		if engine.screenshot_capture(path) {
			engine.logger_infof("screenshot: wrote %s", path)
			engine.ui_toast(&engine_state.ui.ctx, fmt.tprintf("Saved %s", path), .CHECK, 180)
		} else {
			engine.logger_errorf("screenshot: failed to write %s", path)
			engine.ui_toast(
				&engine_state.ui.ctx,
				fmt.tprintf("screenshot failed: %s", path),
				.CLOSE,
				240,
			)
		}
	}

	if screenshot_sequence_remaining > 0 {
		should_sample := (screenshot_sequence_tick % SCREENSHOT_GIF_STRIDE) == 0
		screenshot_sequence_tick += 1
		if !should_sample {
			return
		}

		path := fmt.tprintf("shots/capture_%d.gif", screenshot_sequence_index)
		ok := engine.gif_recorder_capture_frame(&screenshot_sequence_gif, SCREENSHOT_GIF_FPS)
		screenshot_sequence_remaining -= 1
		if !ok {
			screenshot_sequence_remaining = 0
			engine.gif_recorder_destroy(&screenshot_sequence_gif)
			engine.logger_errorf("gif capture: failed to record frame for %s", path)
			engine.ui_toast(
				&engine_state.ui.ctx,
				fmt.tprintf("gif capture failed: %s", path),
				.CLOSE,
				240,
			)
		} else if screenshot_sequence_remaining == 0 {
			engine.logger_infof(
				"gif capture: finished recording %d frames, encoding %s in background",
				SCREENSHOT_SEQUENCE_FRAMES,
				path,
			)
			engine.ui_toast(
				&engine_state.ui.ctx,
				fmt.tprintf("Recording finished. Saving %s...", path),
				.COLLAPSED,
				120,
			)
			if engine.gif_recorder_write_file_async(&screenshot_sequence_gif, path) {
				screenshot_sequence_saving = true
			} else {
				engine.gif_recorder_destroy(&screenshot_sequence_gif)
				engine.logger_errorf("gif capture: failed to write %s", path)
				engine.ui_toast(
					&engine_state.ui.ctx,
					fmt.tprintf("gif write failed: %s", path),
					.CLOSE,
					240,
				)
			}
		}
	}
}

@(private)
_Game_Test_Menu_Back :: enum {
	None,
	Quit,
	To_Start,
	Close_Modal,
}

@(private)
_game_test_menu_back_action :: proc(
	current: Maybe(Game_Scene_Id),
	modal_active: bool,
) -> _Game_Test_Menu_Back {
	if modal_active {
		return .Close_Modal
	}
	if scene_id, has_scene := current.?; has_scene {
		switch scene_id {
		case .Start:
			return .Quit
		case .End:
			return .To_Start
		case .World, .Test, .Physics:
			return .None
		}
	}
	return .None
}

game_action_bind_defaults :: proc(input_action_map: ^engine.Input_Action_Map(Game_Action)) {
	engine.input_bind(input_action_map, Game_Action.Fire, engine.input_mouse_binding(.Left))
	engine.input_bind(input_action_map, Game_Action.Fire, engine.input_keyboard_binding(.Space))
	engine.input_bind(
		input_action_map,
		Game_Action.Fire,
		engine.input_gamepad_button_binding(0, .Right_Face_Down),
	)
	engine.input_bind(input_action_map, Game_Action.Quit, engine.input_keyboard_binding(.Escape))
	engine.input_bind(
		input_action_map,
		Game_Action.Quit,
		engine.input_gamepad_button_binding(0, .Middle_Face_Right),
	)
}

init :: proc() {
	screenshot_args = engine.screenshot_parse_args()
	engine.engine_start(
		&engine_state,
		{
			width = GAME_DEFAULT_SCREEN_WIDTH,
			height = GAME_DEFAULT_SCREEN_HEIGHT,
			title = GAME_DEFAULT_WINDOW_TITLE,
			window_mode = GAME_DEFAULT_WINDOW_MODE,
			ui_theme = engine.LIGHT_THEME,
		},
	)

	engine.input_map_init(
		&game_data.action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.input_camera_map_init(
		&engine_state.camera_action_map,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.input_map_init(
		&game_data.world_action_map,
		0.2,
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	world_input_bind_defaults(&game_data.world_action_map)
	game_action_bind_defaults(&game_data.action_map)

	game_data.music_bus = engine.audio_bus_create()
	game_data.sfx_bus = engine.audio_bus_create()

	screen_size := engine.screen_get_physical_size()
	if engine.post_process_init(&game_data.post_process, int(screen_size.x), int(screen_size.y)) {
		vignette_pass, vignette_err := engine.post_process_vignette_pass(0.5)
		if engine.asset_error_ok(vignette_err) {
			engine.post_process_add_pass(&game_data.post_process, vignette_pass)
		} else {
			engine.logger_warn("Post FX: vignette shader failed to load")
		}
	}

	game_settings_load(&game_data, &engine_state)
	engine_runtime.platform_init(&engine_state)
	engine.texture_atlas_init_with_descriptor(
		&game_data.texture_atlas,
		#load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH),
		#load(GAME_TEXTURE_ATLAS_DESCRIPTOR_RELATIVE_FILE_PATH),
		engine.arena_allocator(&engine_state.gameplay_arena),
	)
	engine.scene_manager_init(&game_data.scene_manager, &game_data)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Start,
		start_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.World,
		world_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Test,
		test_scene_create(),
	)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Physics,
		physics_scene_create(),
	)
	engine.scene_manager_add_scene(&game_data.scene_manager, Game_Scene_Id.End, end_scene_create())
	engine.scene_manager_switch_scene_instant(
		&game_data.scene_manager,
		Game_Scene_Id.Start,
		&engine_state,
	)
}

step :: proc() -> bool {
	// Logic update
	if !engine.engine_update() {
		return false
	}
	if engine.debug_sigint_received() {
		return false
	}
	engine.engine_state_update(&engine_state)
	engine_runtime.platform_update(&engine_state)
	engine.input_begin(&engine_state.input_manager)
	debug_overlay_toggle_on_key(&engine_state)
	game_screenshot_key_poll(&engine_state)

	data := &game_data
	if data.quit_requested {
		data.quit_requested = false
		return false
	}

	rebinding := input_settings_is_rebinding()
	if rebinding {
		engine.input_block_layers(&engine_state.input_manager, {.UI})
	}
	engine.ui_begin(&engine_state.ui, &engine_state.input_manager)
	if rebinding {
		engine.input_unblock_layers(&engine_state.input_manager, {.UI})
	}
	ctx := &engine_state.ui.ctx
	if engine.ui_nav_back_pressed(ctx) {
		switch _game_test_menu_back_action(data.scene_manager.current_scene_id, ctx.modal_active) {
		case .Quit:
			return false
		case .To_Start:
			engine.scene_manager_switch_scene_delayed(&data.scene_manager, .Start)
		case .Close_Modal:
			show_modal = false
		case .None:
		}
	} else if !input_settings_is_rebinding() &&
	   engine.input_action_went_down(
		   data.action_map,
		   &engine_state.input_manager,
		   .Global,
		   Game_Action.Quit,
	   ) {
		return false
	}
	engine.camera_update(&engine_state.camera, &engine_state)
	game_scene_transition_update(data, &engine_state)
	engine.scene_manager_update_scene(&data.scene_manager, &engine_state)

	if data.post_process.initialized {
		screen_size := engine.screen_get_physical_size()
		width := int(screen_size.x)
		height := int(screen_size.y)
		if width != data.post_process.width || height != data.post_process.height {
			engine.post_process_resize(&data.post_process, width, height)
		}
	}

	//Draw update
	post_process_active := data.post_process.initialized && data.post_process_enabled
	if post_process_active {
		engine.post_process_begin(&data.post_process, GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	} else {
		engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	}
	engine.scene_manager_draw_scene(&data.scene_manager, &engine_state)
	debug_overlay_draw(&engine_state)
	if post_process_active {
		engine.post_process_end(&data.post_process)
		engine.post_process_draw(&data.post_process)
	}
	engine.fade_draw(data.scene_fade)
	engine.ui_end(&engine_state.ui)
	engine.ui_render(&engine_state.ui)
	game_screenshot_key_capture(&engine_state)

	screenshot_frame += 1
	if screenshot_args.enabled && !screenshot_done && screenshot_frame >= screenshot_args.frame {
		total_frames := max(screenshot_args.frames, 1)
		if engine.gif_path_is_gif(screenshot_args.path) {
			if !engine.gif_recorder_capture_frame(&screenshot_cli_gif, SCREENSHOT_GIF_FPS) {
				engine.logger_error("gif capture: frame capture failed")
				engine.gif_recorder_destroy(&screenshot_cli_gif)
				screenshot_done = true
			} else {
				screenshot_captured_frames += 1
				if screenshot_captured_frames >= total_frames {
					if engine.gif_recorder_write_file(&screenshot_cli_gif, screenshot_args.path) {
						engine.logger_infof("gif capture: wrote %s", screenshot_args.path)
					} else {
						engine.logger_error("gif capture: write failed")
					}
					engine.gif_recorder_destroy(&screenshot_cli_gif)
					screenshot_done = true
				}
			}
		} else {
			path := engine.screenshot_sequence_path(
				screenshot_args.path,
				screenshot_captured_frames,
				total_frames,
			)
			if engine.screenshot_capture(path) {
				engine.logger_infof("screenshot: wrote %s", path)
			} else {
				engine.logger_error("screenshot: capture failed")
			}
			screenshot_captured_frames += 1
			if screenshot_captured_frames >= total_frames {
				screenshot_done = true
			}
		}
	}
	engine.screen_present()
	if screenshot_done {
		return false
	}

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	data := &game_data
	settings_error := game_settings_save(data)
	if !engine.save_error_ok(settings_error) {
		message_buf: [256]u8
		engine.logger_warnf(
			"settings: %s",
			engine.save_error_format(settings_error, message_buf[:]),
		)
	}
	engine.scene_manager_destroy(&data.scene_manager)
	engine.gif_recorder_destroy(&screenshot_sequence_gif)
	engine.gif_recorder_destroy(&screenshot_cli_gif)
	engine.texture_atlas_destroy(&data.texture_atlas)
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine.audio_bus_destroy(&data.sfx_bus)
	engine.audio_bus_destroy(&data.music_bus)
	engine.post_process_destroy(&data.post_process)
	engine_runtime.platform_shutdown()
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
}

main :: proc() {
	engine_runtime.run({init = init, step = step, shutdown = shutdown}, {})
}
