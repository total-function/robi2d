package engine

import "base:runtime"
import "core:fmt"
import "core:math"
import "core:mem"
import "core:sync"

_debug_tracking_allocator: ^mem.Tracking_Allocator
_debug_sigint_requested: i32

// DEBUG_WATCH_MAX_ENTRIES is the maximum number of watched values in a Debug_Watch_List.
DEBUG_WATCH_MAX_ENTRIES :: 16
// DEBUG_WATCH_NAME_SIZE is the byte capacity of one watched entry's name.
DEBUG_WATCH_NAME_SIZE :: 32
// DEBUG_WATCH_VALUE_SIZE is the byte capacity of one watched entry's value text.
DEBUG_WATCH_VALUE_SIZE :: 64

// Debug_Watch_Entry holds one named debug watch row in fixed buffers, so
// recording a watch allocates nothing.
Debug_Watch_Entry :: struct {
	name_len:  int,
	name:      [DEBUG_WATCH_NAME_SIZE]u8,
	value_len: int,
	value:     [DEBUG_WATCH_VALUE_SIZE]u8,
}

// Debug_Watch_List holds up to DEBUG_WATCH_MAX_ENTRIES named values for an
// in-game debug overlay. Updating an existing name overwrites its row in place.
Debug_Watch_List :: struct {
	entries: [DEBUG_WATCH_MAX_ENTRIES]Debug_Watch_Entry,
	count:   int,
}

// debug_watch_clear removes every entry from the watch list.
debug_watch_clear :: proc(list: ^Debug_Watch_List) {
	list.count = 0
}

// debug_watch_set records or updates a named string value in list. Names and
// values longer than their fixed buffers are truncated. It returns false when
// the name is empty or the list is full and the name is new.
debug_watch_set :: proc(list: ^Debug_Watch_List, name: string, value: string) -> bool {
	if len(name) == 0 {
		return false
	}
	for index in 0 ..< list.count {
		entry := &list.entries[index]
		if string(entry.name[:entry.name_len]) == name {
			entry.value_len = copy(entry.value[:], value)
			return true
		}
	}
	if list.count >= DEBUG_WATCH_MAX_ENTRIES {
		return false
	}
	entry := &list.entries[list.count]
	entry.name_len = copy(entry.name[:], name)
	entry.value_len = copy(entry.value[:], value)
	list.count += 1
	return true
}

// debug_watch_set_int formats an integer into the watch list without heap
// allocation.
debug_watch_set_int :: proc(list: ^Debug_Watch_List, name: string, value: int) -> bool {
	buf: [DEBUG_WATCH_VALUE_SIZE]u8
	return debug_watch_set(list, name, fmt.bprintf(buf[:], "%d", value))
}

// debug_watch_set_float formats a float into the watch list without heap
// allocation.
debug_watch_set_float :: proc(list: ^Debug_Watch_List, name: string, value: f32) -> bool {
	buf: [DEBUG_WATCH_VALUE_SIZE]u8
	return debug_watch_set(list, name, fmt.bprintf(buf[:], "%.2f", value))
}

// debug_watch_set_vec2 formats a 2D vector into the watch list without heap
// allocation.
debug_watch_set_vec2 :: proc(list: ^Debug_Watch_List, name: string, value: Vec2) -> bool {
	buf: [DEBUG_WATCH_VALUE_SIZE]u8
	return debug_watch_set(list, name, fmt.bprintf(buf[:], "%.1f, %.1f", value.x, value.y))
}

// debug_watch_get returns the formatted name and value at index, or false when
// index is out of range. The returned slices point into list.
debug_watch_get :: proc(
	list: ^Debug_Watch_List,
	index: int,
) -> (
	name: string,
	value: string,
	found: bool,
) {
	if index < 0 || index >= list.count {
		return "", "", false
	}
	entry := &list.entries[index]
	return string(entry.name[:entry.name_len]), string(entry.value[:entry.value_len]), true
}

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
