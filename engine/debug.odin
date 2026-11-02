package engine

import "base:runtime"
import "core:fmt"
import "core:mem"

_debug_tracking_allocator: ^mem.Tracking_Allocator

// debug_tracker_create allocates a tracking allocator on top of backing.
// Destroy it with debug_tracker_destroy.
debug_tracker_create :: proc(backing: runtime.Allocator) -> ^mem.Tracking_Allocator {
	tracker := new(mem.Tracking_Allocator)
	mem.tracking_allocator_init(tracker, backing)
	return tracker
}

// debug_tracker_destroy reports any unfreed allocations to stderr, then frees
// the tracker. A nil tracker is safe.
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

// debug_install_tracking_allocator installs a tracking allocator as
// context.allocator. Call it once in main under ODIN_DEBUG.
debug_install_tracking_allocator :: proc() -> runtime.Allocator {
	_debug_tracking_allocator = debug_tracker_create(context.allocator)
	return mem.tracking_allocator(_debug_tracking_allocator)
}

// debug_report_tracking_allocator reports leaks from the installed tracking
// allocator and clears it. It does nothing when no tracker is installed.
debug_report_tracking_allocator :: proc() {
	tracker := _debug_tracking_allocator
	if tracker == nil {
		return
	}

	debug_tracker_destroy(tracker)
	_debug_tracking_allocator = nil
}
