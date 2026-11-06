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
