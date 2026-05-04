package sources

import k2 "../../karl2d"
import k2log "../../karl2d/log"
import "../engine"
import "core:mem"
import "core:fmt"

GAME_DEFAULT_SCREEN_WIDTH :: 1280
GAME_DEFAULT_SCREEN_HEIGHT :: 720
GAME_DEFAULT_SCREEN_CLEAR_COLOR :: k2.DARK_GRAY

GAME_DEFAULT_WINDOW_TITLE :: "Kill the Sun!"
GAME_DEFAULT_WINDOW_MODE :: k2.Window_Mode.Windowed_Resizable

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "../../assets/urizen_onebit_tileset__v2d0.png"

Game_Scene_Id :: enum {
	Test,
}

Game_Scene_Data :: struct {
	bullet_pool: engine.Bullet_Pool,
	scene_map: engine.Scene_Map,
}

game_texture_atlas: engine.Texture_Atlas
game_scene_manager: engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data)
game_state: engine.Game_State

init :: proc() {
	k2.init(
		GAME_DEFAULT_SCREEN_WIDTH,
		GAME_DEFAULT_SCREEN_HEIGHT,
		GAME_DEFAULT_WINDOW_TITLE,
		{window_mode = GAME_DEFAULT_WINDOW_MODE},
	)
	engine.window_init(&game_state.window, GAME_DEFAULT_WINDOW_TITLE, GAME_DEFAULT_WINDOW_MODE)
	engine.screen_init(&game_state.screen, GAME_DEFAULT_SCREEN_WIDTH, GAME_DEFAULT_SCREEN_HEIGHT)
	engine.camera_init(&game_state.camera, game_state)
	// TODO: screen_set_size doesn't work
	// engine.screen_set_size(&game_screen, 800, 600)
	// k2log.info(game_state)
	engine.texture_atlas_load(&game_texture_atlas, #load(GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH))
	engine.scene_manager_init(&game_scene_manager)
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Test, test_scene_create())
	engine.scene_manager_switch_scene_instant(&game_scene_manager, Game_Scene_Id.Test)
}

step :: proc() -> bool {
	if !k2.update() {
		return false
	}

	engine.game_state_update(&game_state)
	engine.camera_update(&game_state.camera, game_state)

	engine.scene_manager_update_scene(game_scene_manager, game_state)

	engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)

	engine.scene_manager_draw_scene(game_scene_manager, game_state)

	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_scene_manager)
	k2.shutdown()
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
