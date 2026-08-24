package tests_engine

import "core:mem"
import "core:testing"

import under_test "../../engine"

@(test)
test_debug_tracking_allocator_records_leaks :: proc(t: ^testing.T) {
	//Given
	prev_allocator := context.allocator
	tracker := under_test.debug_tracker_create(prev_allocator)
	defer under_test.debug_tracker_destroy(tracker)
	context.allocator = mem.tracking_allocator(tracker)
	defer context.allocator = prev_allocator

	//When — an allocation that is never freed
	_ = new(int)

	//Then
	testing.expect(
		t,
		len(tracker.allocation_map) >= 1,
		"unfreed allocation should be recorded",
	)
}

@(test)
test_debug_tracking_allocator_records_frees :: proc(t: ^testing.T) {
	//Given
	prev_allocator := context.allocator
	tracker := under_test.debug_tracker_create(prev_allocator)
	defer under_test.debug_tracker_destroy(tracker)
	context.allocator = mem.tracking_allocator(tracker)
	defer context.allocator = prev_allocator

	//When — an allocation that is freed again
	memory := new(int)
	free(memory)

	//Then
	testing.expect(
		t,
		len(tracker.allocation_map) == 0,
		"freed allocation should not remain recorded",
	)
}
