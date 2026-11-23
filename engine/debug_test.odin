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
