#+build !js
package engine

import "core:mem"
import "core:testing"

@(test)
debug_tracking_allocator_records_leaks :: proc(t: ^testing.T) {
	// Given
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	context.allocator = mem.tracking_allocator(tracker)
	defer context.allocator = prev_allocator

	// When: an allocation that is never freed
	leaked := new(int)

	// Then
	testing.expect(t, len(tracker.allocation_map) >= 1, "unfreed allocation should be recorded")

	// Clean up, so the test run does not report an expected leak.
	free(leaked)
}

@(test)
debug_tracking_allocator_records_frees :: proc(t: ^testing.T) {
	// Given
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	context.allocator = mem.tracking_allocator(tracker)
	defer context.allocator = prev_allocator

	// When: an allocation that is freed again
	memory := new(int)
	free(memory)

	// Then
	testing.expect(
		t,
		len(tracker.allocation_map) == 0,
		"freed allocation should not remain recorded",
	)
}

@(test)
debug_tracker_destroy_frees_with_the_backing_allocator :: proc(t: ^testing.T) {
	// Given a custom backing allocator that records bad frees instead of panicking
	backing: mem.Tracking_Allocator
	mem.tracking_allocator_init(&backing, context.allocator)
	defer mem.tracking_allocator_destroy(&backing)
	backing.bad_free_callback = mem.tracking_allocator_bad_free_callback_add_to_array

	// When a tracker is created and destroyed on that backing
	tracker := debug_tracker_create(mem.tracking_allocator(&backing))
	debug_tracker_destroy(tracker)

	// Then no free went to an allocator that did not own the tracker
	testing.expect(
		t,
		len(backing.bad_free_array) == 0,
		"destroy should free the tracker with its own backing",
	)
}

@(test)
debug_sigint_received_reads_the_request_flag :: proc(t: ^testing.T) {
	// Given a cleared flag
	_debug_sigint_clear()
	testing.expect_value(t, debug_sigint_received(), false)

	// When the signal handler path sets the flag
	_debug_sigint_request()

	// Then the game loop sees the request
	testing.expect_value(t, debug_sigint_received(), true)

	_debug_sigint_clear()
}

@(test)
debug_report_tracking_allocator_ignores_a_second_call :: proc(t: ^testing.T) {
	// Given an installed tracking allocator
	previous_allocator := context.allocator
	context.allocator = debug_install_tracking_allocator()
	testing.expect(t, _debug_tracking_allocator != nil, "a tracker should be installed")

	// When the report runs and the normal allocator is restored
	debug_report_tracking_allocator()
	context.allocator = previous_allocator

	// Then the tracker is cleared
	testing.expect(t, _debug_tracking_allocator == nil, "the report should clear the tracker")

	// When a second report runs
	debug_report_tracking_allocator()

	// Then it does nothing to later allocations
	canary := new(int)
	canary^ = 7
	debug_report_tracking_allocator()
	testing.expect_value(t, canary^, 7)
	free(canary)
}

@(test)
debug_watch_list_sets_and_updates_named_values :: proc(t: ^testing.T) {
	// Given an empty watch list
	list: Debug_Watch_List

	// When values of each type are registered and one is updated
	testing.expect_value(t, debug_watch_set_int(&list, "bullets", 4), true)
	testing.expect_value(t, debug_watch_set_float(&list, "zoom", 1.5), true)
	testing.expect_value(t, debug_watch_set_vec2(&list, "target", {12, -8}), true)
	testing.expect_value(t, debug_watch_set_int(&list, "bullets", 9), true)

	// Then the count stays 3 and the updated entry holds the latest value
	testing.expect_value(t, list.count, 3)
	name_0, value_0, found_0 := debug_watch_get(&list, 0)
	testing.expect_value(t, found_0, true)
	testing.expect_value(t, name_0, "bullets")
	testing.expect_value(t, value_0, "9")

	name_1, value_1, found_1 := debug_watch_get(&list, 1)
	testing.expect_value(t, found_1, true)
	testing.expect_value(t, name_1, "zoom")
	testing.expect_value(t, value_1, "1.50")

	name_2, value_2, found_2 := debug_watch_get(&list, 2)
	testing.expect_value(t, found_2, true)
	testing.expect_value(t, name_2, "target")
	testing.expect_value(t, value_2, "12.0, -8.0")
}

@(test)
debug_watch_list_rejects_overflow_and_clears :: proc(t: ^testing.T) {
	// Given a full watch list
	list: Debug_Watch_List
	name_buf: [16]u8
	for index in 0 ..< DEBUG_WATCH_MAX_ENTRIES {
		label := string(name_buf[:copy(name_buf[:], "k")])
		_ = label
		name_buf[0] = u8('a' + index)
		testing.expect_value(t, debug_watch_set_int(&list, string(name_buf[:1]), index), true)
	}

	// When an extra key or an empty key is added
	overflow := debug_watch_set(&list, "extra", "1")
	empty := debug_watch_set(&list, "", "1")

	// Then both are rejected, and clear empties the list
	testing.expect_value(t, overflow, false)
	testing.expect_value(t, empty, false)
	debug_watch_clear(&list)
	testing.expect_value(t, list.count, 0)
	_, _, found := debug_watch_get(&list, 0)
	testing.expect_value(t, found, false)
}
