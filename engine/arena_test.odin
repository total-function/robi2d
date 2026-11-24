#+build !js
package engine

import "core:mem"
import "core:testing"

@(test)
arena_aligned_alloc_after_reset_is_aligned :: proc(t: ^testing.T) {
	// Given an arena with a recycled block
	arena: Arena
	arena_init(&arena)
	defer arena_destroy(&arena)

	first, first_err := mem.alloc_bytes_non_zeroed(
		1024,
		mem.DEFAULT_ALIGNMENT,
		arena_allocator(&arena),
	)
	testing.expect_value(t, first_err, mem.Allocator_Error.None)
	testing.expect(t, len(first) == 1024, "expected the first allocation to succeed")
	arena_reset(&arena)

	// When a cache-line-aligned allocation follows the reset
	second, second_err := mem.alloc_bytes_non_zeroed(1024, 64, arena_allocator(&arena))

	// Then the recycled block still honors the requested alignment
	testing.expect_value(t, second_err, mem.Allocator_Error.None)
	testing.expect(t, len(second) == 1024, "expected the second allocation to succeed")
	testing.expect_value(t, uintptr(raw_data(second)) % 64, uintptr(0))
}

@(test)
arena_map_after_reset_is_usable :: proc(t: ^testing.T) {
	// Given an arena block recycled after a reset
	arena: Arena
	arena_init(&arena)
	defer arena_destroy(&arena)

	first, first_err := mem.alloc_bytes_non_zeroed(
		64,
		mem.DEFAULT_ALIGNMENT,
		arena_allocator(&arena),
	)
	testing.expect_value(t, first_err, mem.Allocator_Error.None)
	testing.expect(t, len(first) == 64, "expected the setup allocation to succeed")
	arena_reset(&arena)

	// When a map is created from the arena
	values := make(map[int]int, 8, arena_allocator(&arena))
	values[2] = 20

	// Then the map works on the recycled block
	value, found := values[2]
	testing.expect(t, found, "expected the map key to be present")
	testing.expect_value(t, value, 20)
}

@(test)
arena_usage_reports_used_and_reserved_bytes :: proc(t: ^testing.T) {
	// Given a fresh arena
	arena: Arena
	arena_init(&arena, block_size = 4096)
	defer arena_destroy(&arena)
	before := arena_usage(&arena)
	testing.expect_value(t, before.used_bytes, 0)

	// When 256 bytes are allocated and then reset
	_, alloc_err := mem.alloc_bytes_non_zeroed(256, mem.DEFAULT_ALIGNMENT, arena_allocator(&arena))
	testing.expect_value(t, alloc_err, mem.Allocator_Error.None)
	during := arena_usage(&arena)
	arena_reset(&arena)
	after := arena_usage(&arena)

	// Then used bytes rise on allocation and return to zero after reset
	testing.expect(t, during.used_bytes >= 256)
	testing.expect(t, during.capacity_bytes >= 4096)
	testing.expect_value(t, after.used_bytes, 0)
}
