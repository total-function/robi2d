#+build !js
package engine

import "core:testing"

@(test)
engine_shutdown_before_init_is_safe :: proc(t: ^testing.T) {
	// Given no engine initialization
	_engine_initialized = false

	// When shutdown runs and runs again
	engine_shutdown()
	engine_shutdown()

	// Then it returns without touching karl2d and keeps the flag clear
	testing.expect(t, !_engine_initialized, "shutdown before init must leave the engine stopped")
}

@(test)
engine_init_options_builder_overrides_defaults :: proc(t: ^testing.T) {
	// Given the default options builder
	builder := engine_init_options()

	// When the common options are overridden
	engine_init_options_set_window_mode(&builder, .Borderless_Fullscreen)
	engine_init_options_set_fps_limit(&builder, 120)
	engine_init_options_set_anti_alias(&builder, true)
	engine_init_options_set_vsync(&builder, false)
	engine_init_options_set_depth_test(&builder, true)
	options := engine_init_options_build(&builder)

	// Then the built options carry every override
	testing.expect_value(t, options.window_mode, Window_Mode.Borderless_Fullscreen)
	testing.expect_value(t, options.fps_limit, 120)
	testing.expect_value(t, options.anti_alias, true)
	testing.expect_value(t, options.disable_vsync, true)
	testing.expect_value(t, options.depth_test, true)
}
