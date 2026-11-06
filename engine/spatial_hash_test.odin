#+build !js
package engine

import "core:testing"

@(test)
spatial_hash_query_finds_items_in_a_rect :: proc(t: ^testing.T) {
	// Given
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 8)
	defer spatial_hash_destroy(&spatial_hash)
	spatial_hash_insert(&spatial_hash, {5, 5}, 0)
	spatial_hash_insert(&spatial_hash, {15, 5}, 1)
	spatial_hash_insert(&spatial_hash, {25, 5}, 2)
	found: [dynamic]int
	defer delete(found)

	// When
	spatial_hash_query(&spatial_hash, {0, 0, 20, 10}, &found)

	// Then
	testing.expect_value(t, len(found), 2)
}

@(test)
spatial_hash_query_handles_negative_positions :: proc(t: ^testing.T) {
	// Given
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 8)
	defer spatial_hash_destroy(&spatial_hash)
	spatial_hash_insert(&spatial_hash, {-15, -15}, 0)
	spatial_hash_insert(&spatial_hash, {15, 15}, 1)
	found: [dynamic]int
	defer delete(found)

	// When
	spatial_hash_query(&spatial_hash, {-20, -20, 10, 10}, &found)

	// Then
	testing.expect_value(t, len(found), 1)
	testing.expect_value(t, found[0], 0)
}

@(test)
spatial_hash_clear_removes_all_items :: proc(t: ^testing.T) {
	// Given
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 8)
	defer spatial_hash_destroy(&spatial_hash)
	spatial_hash_insert(&spatial_hash, {5, 5}, 0)
	spatial_hash_insert(&spatial_hash, {15, 5}, 1)
	found: [dynamic]int
	defer delete(found)

	// When
	spatial_hash_clear(&spatial_hash)
	spatial_hash_query(&spatial_hash, {-100, -100, 200, 200}, &found)

	// Then
	testing.expect_value(t, len(found), 0)
}

@(test)
spatial_hash_rejects_items_over_capacity :: proc(t: ^testing.T) {
	// Given
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 2)
	defer spatial_hash_destroy(&spatial_hash)

	// When
	first := spatial_hash_insert(&spatial_hash, {5, 5}, 0)
	second := spatial_hash_insert(&spatial_hash, {15, 5}, 1)
	third := spatial_hash_insert(&spatial_hash, {25, 5}, 2)

	// Then
	testing.expect_value(t, first, true)
	testing.expect_value(t, second, true)
	testing.expect_value(t, third, false)
}

@(test)
spatial_hash_destroy_uses_its_allocator :: proc(t: ^testing.T) {
	// Given
	arena: Arena
	arena_init(&arena)
	defer arena_destroy(&arena)
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 8, arena_allocator(&arena))
	spatial_hash_insert(&spatial_hash, {5, 5}, 0)

	// When
	spatial_hash_destroy(&spatial_hash)

	// Then
	testing.expect_value(t, len(spatial_hash.items), 0)
}

@(test)
spatial_hash_query_rejects_a_negative_size :: proc(t: ^testing.T) {
	// Given
	spatial_hash: Spatial_Hash(int)
	spatial_hash_init(&spatial_hash, 10, 8)
	defer spatial_hash_destroy(&spatial_hash)
	spatial_hash_insert(&spatial_hash, {5, 5}, 0)
	found: [dynamic]int
	defer delete(found)

	// When
	spatial_hash_query(&spatial_hash, {0, 0, -1, 10}, &found)

	// Then
	testing.expect_value(t, len(found), 0)
}
