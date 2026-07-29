package game_test

import "../../engine"
import "core:fmt"
import "core:mem"

GAME_DEFAULT_SCREEN_WIDTH :: 1280
GAME_DEFAULT_SCREEN_HEIGHT :: 720
GAME_DEFAULT_SCREEN_CLEAR_COLOR :: engine.COLOR_DARK_GRAY

GAME_DEFAULT_WINDOW_TITLE :: "Test Game!"
GAME_DEFAULT_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "assets/urizen_onebit_tileset__v2d0.png"

Game_Scene_Id :: enum {
	Test,
}

Game_Scene_Data :: union {
	Test_Scene_Data,
}

SCENE_ARENA_SIZE :: 64 * mem.Kilobyte
GAMEPLAY_ARENA_SIZE :: 64 * mem.Kilobyte

scene_arena_buffer: [SCENE_ARENA_SIZE]u8
gameplay_arena_buffer: [GAMEPLAY_ARENA_SIZE]u8

game_texture_atlas: engine.Texture_Atlas
game_scene_manager: engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data)
game_state: engine.Game_State

init :: proc() {
	game_state.scene_arena = mem.Arena{}
	engine.arena_init_fixed(&game_state.scene_arena.(mem.Arena), scene_arena_buffer[:])
	game_state.gameplay_arena = mem.Arena{}
	engine.arena_init_fixed(&game_state.gameplay_arena.(mem.Arena), gameplay_arena_buffer[:])

	engine.engine_init(
		GAME_DEFAULT_SCREEN_WIDTH,
		GAME_DEFAULT_SCREEN_HEIGHT,
		GAME_DEFAULT_WINDOW_TITLE,
		{window_mode = GAME_DEFAULT_WINDOW_MODE},
	)
	engine.window_init(&game_state.window, GAME_DEFAULT_WINDOW_TITLE, GAME_DEFAULT_WINDOW_MODE)
	engine.camera_init(&game_state.camera, {GAME_DEFAULT_SCREEN_WIDTH, GAME_DEFAULT_SCREEN_HEIGHT})
	engine.ui_init(&game_state.ui)
	engine.ui_set_theme(&game_state.ui, engine.LIGHT_THEME)
	engine.texture_atlas_load(&game_texture_atlas, #load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH))
	engine.cursor_set_visible(true)
	engine.scene_manager_init(&game_scene_manager)
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Test, test_scene_create())
	engine.scene_manager_switch_scene_instant(&game_scene_manager, Game_Scene_Id.Test, &game_state)
}

step :: proc() -> bool {
	// Logic update
	if !engine.engine_update() {
		return false
	}
	engine.game_state_update(&game_state)
	engine.input_manager_begin(&game_state.input_manager)
	engine.camera_update(&game_state.camera, &game_state)
	engine.ui_begin(&game_state.ui, &game_state.input_manager)
	engine.scene_manager_update_scene(game_scene_manager, &game_state)

	//Draw update
	engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	engine.scene_manager_draw_scene(game_scene_manager, &game_state)
	engine.ui_end(&game_state.ui)
	engine.ui_render(&game_state.ui)
	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_scene_manager)
	engine.engine_shutdown()
}

main :: proc() {
	when ODIN_DEBUG {
		track: mem.Tracking_Allocator
		mem.tracking_allocator_init(&track, context.allocator)
		context.allocator = mem.tracking_allocator(&track)

		defer {
			if len(track.allocation_map) > 0 {
				fmt.eprintf("=== %v allocations not freed: ===\n", len(track.allocation_map))
				for _, entry in track.allocation_map {
					fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
				}
			}
			mem.tracking_allocator_destroy(&track)
		}
	}

	init()
	for step() {}
	shutdown()
}
