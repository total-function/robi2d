package engine

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:sync"

_debug_tracking_allocator: ^mem.Tracking_Allocator
_debug_sigint_requested: i32

// debug_tracker_create allocates a tracking allocator on top of backing.
// The tracker and its bookkeeping come from backing, so destroy frees both with
// the same allocator. Destroy it with debug_tracker_destroy.
debug_tracker_create :: proc(backing: runtime.Allocator) -> ^mem.Tracking_Allocator {
	tracker := new(mem.Tracking_Allocator, backing)
	mem.tracking_allocator_init(tracker, backing, backing)
	return tracker
}

// debug_tracker_destroy reports any unfreed allocations to stderr, then frees
// the tracker with its backing allocator. A nil tracker is safe.
debug_tracker_destroy :: proc(tracker: ^mem.Tracking_Allocator) {
	if tracker == nil {
		return
	}

	if len(tracker.allocation_map) > 0 {
		fmt.eprintf("=== %v allocations not freed: ===\n", len(tracker.allocation_map))
		for _, entry in tracker.allocation_map {
			fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
		}
	}
	backing := tracker.backing
	mem.tracking_allocator_destroy(tracker)
	free(tracker, backing)
}

// debug_assert_finite asserts that a value is not NaN or infinite in a debug
// build. Call it on positions and speeds where a bad divide can spread. It
// compiles to nothing in a release build.
debug_assert_finite :: proc(value: f32, name: string) {
	when ODIN_DEBUG {
		assert(!math.is_nan(value) && !math.is_inf(value), name)
	} else {
		// Keep the math import used in a release build, where the guard is gone.
		_ = math.INF_F32
		_ = value
		_ = name
	}
}

// debug_install_tracking_allocator installs a tracking allocator as
// context.allocator. Call it once in main under ODIN_DEBUG.
debug_install_tracking_allocator :: proc() -> runtime.Allocator {
	_debug_tracking_allocator = debug_tracker_create(context.allocator)
	return mem.tracking_allocator(_debug_tracking_allocator)
}

// debug_report_tracking_allocator reports leaks from the installed tracking
// allocator and clears it. A second call does nothing, so the report prints once.
// It also does nothing when no tracker is installed.
debug_report_tracking_allocator :: proc() {
	tracker := _debug_tracking_allocator
	if tracker == nil {
		return
	}

	debug_tracker_destroy(tracker)
	_debug_tracking_allocator = nil
}

// debug_install_sigint_handler asks the OS to set a request flag on Ctrl+C.
// Linux and macOS install a SIGINT handler with sigaction. Windows uses
// SetConsoleCtrlHandler for the console control events. Other targets,
// including the web build, do nothing.
//
// Call it once in main. The handler only sets an atomic flag. The game loop
// polls `debug_sigint_received` and exits through its normal shutdown path, so
// the leak report still runs.
debug_install_sigint_handler :: proc() {
	when ODIN_OS == .Linux || ODIN_OS == .Darwin {
		_debug_posix_install_sigint_handler()
	} else when ODIN_OS == .Windows {
		_debug_windows_install_sigint_handler()
	}
}

// debug_sigint_received returns true after the installed signal handler saw
// Ctrl+C. It is safe to call from the game loop. The flag stays set.
debug_sigint_received :: proc() -> bool {
	return sync.atomic_load(&_debug_sigint_requested) != 0
}

// _debug_sigint_request is the only code that sets the request flag. The signal
// handler and the unit test both call it.
@(private)
_debug_sigint_request :: proc "contextless" () {
	sync.atomic_store(&_debug_sigint_requested, 1)
}

@(private)
_debug_sigint_clear :: proc() {
	sync.atomic_store(&_debug_sigint_requested, 0)
}
