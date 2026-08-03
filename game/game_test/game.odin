package game_test

import "../../engine"
GAME_DEFAULT_SCREEN_WIDTH :: 1280
GAME_DEFAULT_SCREEN_HEIGHT :: 720
GAME_DEFAULT_SCREEN_CLEAR_COLOR :: engine.COLOR_DARK_GRAY

GAME_DEFAULT_WINDOW_TITLE :: "Test Game!"
GAME_DEFAULT_WINDOW_MODE :: engine.Window_Mode.Windowed_Resizable

GAME_TEXTURE_ATLAS_RELATIVE_FILE_PATH :: "assets/urizen_onebit_tileset__v2d0.png"

Game_Scene_Id :: enum {
	Start,
	Test,
	End,
}

Game_Scene_Data :: union {
	Start_Scene_Data,
	Test_Scene_Data,
	End_Scene_Data,
}

Game_Action :: enum {
	Fire,
	Move_Up,
	Move_Down,
	Move_Left,
	Move_Right,
}

game_texture_atlas: engine.Texture_Atlas
game_scene_manager: engine.Scene_Manager(Game_Scene_Id, Game_Scene_Data)
game_state: engine.Game_State
game_action_map: engine.Input_Action_Map(Game_Action)

init :: proc() {
	engine.arena_init(&game_state.scene_arena)
	engine.arena_init(&game_state.gameplay_arena)

	engine.input_action_map_init(
		&game_action_map,
		0.2,
		engine.arena_allocator(&game_state.gameplay_arena),
	)
	engine.input_action_bind(&game_action_map, Game_Action.Fire, engine.mouse_binding(.Left))
	engine.input_action_bind(&game_action_map, Game_Action.Fire, engine.keyboard_binding(.Space))
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Fire,
		engine.gamepad_button_binding(0, .Right_Face_Down),
	)
	engine.input_action_bind(&game_action_map, Game_Action.Move_Up, engine.keyboard_binding(.W))
	engine.input_action_bind(&game_action_map, Game_Action.Move_Up, engine.keyboard_binding(.Up))
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Up,
		engine.gamepad_axis_binding(0, .Left_Stick_Y, -1),
	)
	engine.input_action_bind(&game_action_map, Game_Action.Move_Down, engine.keyboard_binding(.S))
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Down,
		engine.keyboard_binding(.Down),
	)
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Down,
		engine.gamepad_axis_binding(0, .Left_Stick_Y, 1),
	)
	engine.input_action_bind(&game_action_map, Game_Action.Move_Left, engine.keyboard_binding(.A))
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Left,
		engine.keyboard_binding(.Left),
	)
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Left,
		engine.gamepad_axis_binding(0, .Left_Stick_X, -1),
	)
	engine.input_action_bind(&game_action_map, Game_Action.Move_Right, engine.keyboard_binding(.D))
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Right,
		engine.keyboard_binding(.Right),
	)
	engine.input_action_bind(
		&game_action_map,
		Game_Action.Move_Right,
		engine.gamepad_axis_binding(0, .Left_Stick_X, 1),
	)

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
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Start, start_scene_create())
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.Test, test_scene_create())
	engine.scene_manager_add_scene(&game_scene_manager, Game_Scene_Id.End, end_scene_create())
	engine.scene_manager_switch_scene_instant(
		&game_scene_manager,
		Game_Scene_Id.Start,
		&game_state,
	)
}

step :: proc() -> bool {
	// Logic update
	if !engine.engine_update() {
		return false
	}
	engine.game_state_update(&game_state)
	engine.input_manager_begin(&game_state.input_manager)
	engine.ui_begin(&game_state.ui, &game_state.input_manager)
	engine.camera_update(&game_state.camera, &game_state)
	engine.scene_manager_update_scene(&game_scene_manager, &game_state)

	//Draw update
	engine.screen_clear(GAME_DEFAULT_SCREEN_CLEAR_COLOR)
	engine.scene_manager_draw_scene(&game_scene_manager, &game_state)
	engine.ui_end(&game_state.ui)
	engine.ui_render(&game_state.ui)
	engine.screen_present()

	free_all(context.temp_allocator)
	return true
}

shutdown :: proc() {
	engine.scene_manager_destroy(&game_scene_manager)
	engine.input_action_map_destroy(&game_action_map)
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
