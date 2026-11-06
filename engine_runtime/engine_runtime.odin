// Package engine_runtime runs one game loop and plugs an optional platform
// backend into the engine.
//
// The game package exports plain init, step, and shutdown procs. A desktop
// wrapper passes an SDL3 Platform. The karl2d web entry calls the same game
// procs directly and leaves Platform zero.
package engine_runtime

import "../engine"

// Platform holds optional backend callbacks. A desktop wrapper installs SDL3
// here. Web and headless builds leave it zero.
Platform :: struct {
	// init runs inside the game's init, after the engine services exist.
	init:     proc(engine_state: ^engine.Engine_State),
	// update runs once per frame, after engine_update and before input_begin.
	update:   proc(engine_state: ^engine.Engine_State),
	// shutdown runs inside the game's shutdown, before the window is destroyed.
	shutdown: proc(),
}

// Run_Procs holds the game callbacks.
Run_Procs :: struct {
	init:     proc(),
	step:     proc() -> bool,
	shutdown: proc(),
}

@(private)
_platform: Platform

// run installs the signal handler and the debug allocator, then runs the game
// until `step` returns false.
//
// The game's init, step, and shutdown call platform_init, platform_update, and
// platform_shutdown so the backend hooks stay in the right places.
run :: proc(procs: Run_Procs, platform: Platform) {
	engine.debug_install_sigint_handler()
	when ODIN_DEBUG {
		context.allocator = engine.debug_install_tracking_allocator()
	}

	_platform = platform
	procs.init()
	for procs.step() {}
	procs.shutdown()

	when ODIN_DEBUG {
		engine.debug_report_tracking_allocator()
	}
}

// platform_init runs the backend init callback when one is installed.
platform_init :: proc(engine_state: ^engine.Engine_State) {
	if _platform.init != nil {
		_platform.init(engine_state)
	}
}

// platform_update runs the backend update callback when one is installed.
platform_update :: proc(engine_state: ^engine.Engine_State) {
	if _platform.update != nil {
		_platform.update(engine_state)
	}
}

// platform_shutdown runs the backend shutdown callback when one is installed.
platform_shutdown :: proc() {
	if _platform.shutdown != nil {
		_platform.shutdown()
	}
}
