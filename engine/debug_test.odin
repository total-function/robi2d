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
