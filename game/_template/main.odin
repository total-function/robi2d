// Minimal Robi2D game. Copy this directory with `make new GAME=my_game`,
// then build it with `make run GAME=my_game`.
package game

import "../../engine"
import "base:runtime"

TEMPLATE_SCREEN_WIDTH :: 1280
TEMPLATE_SCREEN_HEIGHT :: 720
TEMPLATE_WINDOW_TITLE :: "My Game"
TEMPLATE_CLEAR_COLOR :: engine.COLOR_DARK_GRAY

Game_Scene_Id :: enum {
	Main,
}

Game_Scene_Data :: struct {}

// Game_Data is the shared game state that outlives every scene. The scene
// manager passes it to every callback, and the engine never reads it.
Game_Data :: struct {
	scene_manager: engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data, Game_Data),
}

screenshot_args: engine.Screenshot_Args
screenshot_frame: int
screenshot_done: bool

engine_state: engine.Engine_State
game_data: Game_Data

main_scene_init :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	allocator: runtime.Allocator,
) {}

main_scene_update :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {}

main_scene_draw :: proc(
	scene_data: ^Game_Scene_Data,
	game_data: ^Game_Data,
	engine_state: ^engine.Engine_State,
) {
	engine.camera_begin(engine_state.camera)
	engine.shapes_draw_rectangle({-32, -32, 64, 64}, engine.COLOR_WHITE)
	engine.camera_end()

	// The UI window is drawn in screen space, after camera_end.
	ctx := &engine_state.ui.ctx
	if engine.ui_window(ctx, "Game", {16, 16, 320, 160}) {}
}

main_scene_destroy :: proc(scene_data: ^Game_Scene_Data, game_data: ^Game_Data) {}

main_scene_create :: proc() -> engine.Scene(Game_Scene_Data, Game_Data) {
	return {
		scene_data = Game_Scene_Data{},
		scene_init = main_scene_init,
		scene_update = main_scene_update,
		scene_draw = main_scene_draw,
		scene_destroy = main_scene_destroy,
	}
}

init :: proc() {
	screenshot_args = engine.screenshot_parse_args()
	engine.arena_init(&engine_state.scene_arena)
	engine.arena_init(&engine_state.gameplay_arena)

	engine.engine_init(
		TEMPLATE_SCREEN_WIDTH,
		TEMPLATE_SCREEN_HEIGHT,
		TEMPLATE_WINDOW_TITLE,
		{window_mode = .Windowed_Resizable},
	)
	engine.window_init(&engine_state.window, TEMPLATE_WINDOW_TITLE, .Windowed_Resizable)
	engine.camera_init(&engine_state.camera, {TEMPLATE_SCREEN_WIDTH, TEMPLATE_SCREEN_HEIGHT})
	engine.ui_init(&engine_state.ui)
	engine.ui_set_theme(&engine_state.ui, engine.DARK_THEME)

	engine.scene_manager_init(&game_data.scene_manager, &game_data)
	engine.scene_manager_add_scene(
		&game_data.scene_manager,
		Game_Scene_Id.Main,
		main_scene_create(),
	)
	engine.scene_manager_switch_scene_instant(
		&game_data.scene_manager,
		Game_Scene_Id.Main,
		&engine_state,
	)
}

step :: proc() -> bool {
	if !engine.engine_update() {
		return false
	}
	if engine.debug_sigint_received() {
		return false
	}
	engine.engine_state_update(&engine_state)
	engine.input_begin(&engine_state.input_manager)
	engine.ui_begin(&engine_state.ui, &engine_state.input_manager)
	engine.camera_update(&engine_state.camera, &engine_state)
	engine.engine_state_update_mouse(&engine_state)
	engine.scene_manager_update_scene(&game_data.scene_manager, &engine_state)

	engine.screen_clear(TEMPLATE_CLEAR_COLOR)
	engine.scene_manager_draw_scene(&game_data.scene_manager, &engine_state)

	engine.ui_end(&engine_state.ui)
	engine.ui_render(&engine_state.ui)

	screenshot_frame += 1
	if screenshot_args.enabled && !screenshot_done && screenshot_frame >= screenshot_args.frame {
		if engine.screenshot_capture(screenshot_args.path) {
			engine.logger_infof("screenshot: wrote %s", screenshot_args.path)
		} else {
			engine.logger_error("screenshot: capture failed")
		}
		screenshot_done = true
	}
	engine.screen_present()
	if screenshot_done {
		return false
	}

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_data.scene_manager)
	engine.ui_destroy(&engine_state.ui)
	engine.arena_destroy(&engine_state.scene_arena)
	engine.arena_destroy(&engine_state.gameplay_arena)
	engine.window_destroy(&engine_state.window)
	engine.engine_shutdown()
}

main :: proc() {
	engine.debug_install_sigint_handler()

	when ODIN_DEBUG {context.allocator = engine.debug_install_tracking_allocator()}

	init()
	for step() {}
	shutdown()

	when ODIN_DEBUG {engine.debug_report_tracking_allocator()}
}
