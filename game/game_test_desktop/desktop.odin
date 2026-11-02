// Package game_test_desktop runs the common demo with the SDL3 input backend.
// It is the only package that imports both the game and engine_sdl3.
package game_test_desktop

import engine "../../engine"
import engine_sdl3 "../../engine_sdl3"
import game "../game_test"

main :: proc() {
	if !engine_sdl3.sdl3_init() {
		return
	}
	game.game_set_platform(
		game.Game_Platform {
			init = desktop_platform_init,
			update = engine_sdl3.sdl3_update,
			shutdown = engine_sdl3.sdl3_shutdown,
		},
	)
	game.main()
}

// desktop_platform_init connects the OS clipboard to the UI text fields.
@(private)
desktop_platform_init :: proc(engine_state: ^engine.Engine_State) {
	engine.ui_set_clipboard(
		&engine_state.ui,
		engine_sdl3.sdl3_set_clipboard,
		engine_sdl3.sdl3_get_clipboard,
	)
}
