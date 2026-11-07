// Package game_desktop runs the examples app with the SDL3 input backend.
// It is the only package that imports the game, the runtime, and engine_sdl3.
package game_desktop

import game ".."
import engine "../../../engine"
import engine_runtime "../../../engine_runtime"
import engine_sdl3 "../../../engine_sdl3"

main :: proc() {
	if !engine_sdl3.sdl3_init() {
		return
	}
	engine_runtime.run(
		{init = game.init, step = game.step, shutdown = game.shutdown},
		{
			init = desktop_platform_init,
			update = engine_sdl3.sdl3_update,
			shutdown = engine_sdl3.sdl3_shutdown,
		},
	)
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
