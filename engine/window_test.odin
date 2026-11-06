#+build !js
package engine

import "core:mem"
import "core:testing"

@(test)
window_init_copies_title :: proc(t: ^testing.T) {
	// Given a title in a buffer the caller can change
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	allocator := mem.tracking_allocator(tracker)
	title_buffer: [16]u8
	title := "Game Window"
	copy(title_buffer[:], title)
	window: Window
	defer window_destroy(&window)

	// When window_init stores the title
	window_init(&window, string(title_buffer[:len(title)]), .Windowed, allocator)

	// Then the stored copy does not change when the source does
	title_buffer[0] = 'X'
	testing.expect_value(t, window.title, title)
	testing.expect(t, len(tracker.allocation_map) == 1, "the title copy should be tracked")
}

@(test)
window_destroy_frees_title_and_clears_window :: proc(t: ^testing.T) {
	// Given a window with a copied title
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	window: Window
	window_init(&window, "Game Window", .Windowed, mem.tracking_allocator(tracker))
	testing.expect(t, len(tracker.allocation_map) == 1, "the title copy should be tracked")

	// When the window is destroyed
	window_destroy(&window)

	// Then the title is freed and every field is zero
	testing.expect_value(t, window, Window{})
	testing.expect(t, len(tracker.allocation_map) == 0, "the title copy should be freed")
}

@(test)
window_destroy_twice_is_safe :: proc(t: ^testing.T) {
	// Given a window that was already destroyed
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	window: Window
	window_init(&window, "Game Window", .Windowed, mem.tracking_allocator(tracker))
	window_destroy(&window)

	// When destroy runs again
	window_destroy(&window)

	// Then the zero value is still clear and nothing is freed twice
	testing.expect_value(t, window, Window{})
	testing.expect(t, len(tracker.allocation_map) == 0, "a second destroy should not allocate")
}

@(test)
window_empty_title_is_safe :: proc(t: ^testing.T) {
	// Given an empty title
	prev_allocator := context.allocator
	tracker := debug_tracker_create(prev_allocator)
	defer debug_tracker_destroy(tracker)
	window: Window

	// When the window is initialized and destroyed
	window_init(&window, "", .Windowed, mem.tracking_allocator(tracker))
	testing.expect_value(t, window.title, "")
	window_destroy(&window)

	// Then the empty title needs no allocation and destroy is safe
	testing.expect_value(t, window, Window{})
	testing.expect(t, len(tracker.allocation_map) == 0, "an empty title should not allocate")
}
