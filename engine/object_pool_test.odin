#+build !js
package engine

import "base:runtime"
import "core:testing"

Test_Object :: struct {
	handle: Object_Handle,
	value:  int,
}

Test_Object_Pool :: Object_Pool(Test_Object, Object_Handle)

@(test)
object_pool_init_empty :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)

	// When
	len := object_pool_len(object_pool)
	cap := object_pool_cap(object_pool)
	_, ok_get := object_pool_get(&object_pool, {idx = 1})
	ok_valid := object_pool_is_valid(&object_pool, {idx = 1})
	count := 0
	it := object_pool_iterator_make(&object_pool)
	for _ in object_pool_iterate(&it) {
		count += 1
	}

	// Then
	testing.expect_value(t, len, 0)
	testing.expect_value(t, cap, 0)
	testing.expect_value(t, ok_get, false)
	testing.expect_value(t, ok_valid, false)
	testing.expect_value(t, count, 0)
}

@(test)
object_pool_add_returns_valid_handle :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)

	// When
	handle, err := object_pool_add(&object_pool, Test_Object{value = 42})

	// Then
	testing.expect_value(t, err, runtime.Allocator_Error.None)
	testing.expect(t, handle.idx > 0, "new handle idx should be greater than 0")
	testing.expect_value(t, object_pool_len(object_pool), 1)
	testing.expect_value(t, object_pool_is_valid(&object_pool, handle), true)
	object, ok := object_pool_get(&object_pool, handle)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, object.value, 42)
}

@(test)
object_pool_remove_existing :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})

	// When
	found, err := object_pool_remove(&object_pool, handle)

	// Then
	testing.expect_value(t, found, true)
	testing.expect_value(t, err, runtime.Allocator_Error.None)
	testing.expect_value(t, object_pool_len(object_pool), 0)
	testing.expect_value(t, object_pool_is_valid(&object_pool, handle), false)
	_, ok := object_pool_get(&object_pool, handle)
	testing.expect_value(t, ok, false)
}

@(test)
object_pool_remove_invalid_handle :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)

	// When
	found_zero, _ := object_pool_remove(&object_pool, {idx = 0})
	found_never, _ := object_pool_remove(&object_pool, {idx = 9999})

	// Then
	testing.expect_value(t, found_zero, false)
	testing.expect_value(t, found_never, false)
}

@(test)
object_pool_remove_twice :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})

	// When
	first, _ := object_pool_remove(&object_pool, handle)
	second, _ := object_pool_remove(&object_pool, handle)

	// Then
	testing.expect_value(t, first, true)
	testing.expect_value(t, second, false)
}

@(test)
object_pool_handle_reuse_bumps_generation :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	old_handle, _ := object_pool_add(&object_pool, Test_Object{value = 1})
	_, _ = object_pool_remove(&object_pool, old_handle) // Setup: the next add reuses the slot.

	// When
	new_handle, _ := object_pool_add(&object_pool, Test_Object{value = 2})

	// Then
	testing.expect_value(t, new_handle.idx, old_handle.idx)
	testing.expect(t, new_handle.gen > old_handle.gen, "reused handle gen should be bumped")
	testing.expect_value(t, object_pool_is_valid(&object_pool, old_handle), false)
	testing.expect_value(t, object_pool_is_valid(&object_pool, new_handle), true)
	object, ok := object_pool_get(&object_pool, new_handle)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, object.value, 2)
}

@(test)
object_pool_is_valid_states :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	live_handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})
	removed_handle, _ := object_pool_add(&object_pool, Test_Object{value = 43})
	_, _ = object_pool_remove(&object_pool, removed_handle) // Setup: read the removed state next.

	// When
	live_valid := object_pool_is_valid(&object_pool, live_handle)
	removed_valid := object_pool_is_valid(&object_pool, removed_handle)
	zero_valid := object_pool_is_valid(&object_pool, {idx = 0})
	never_valid := object_pool_is_valid(&object_pool, {idx = 9999})

	// Then
	testing.expect_value(t, live_valid, true)
	testing.expect_value(t, removed_valid, false)
	testing.expect_value(t, zero_valid, false)
	testing.expect_value(t, never_valid, false)
}

@(test)
object_pool_get_missing_handle :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	removed_handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})
	_, _ = object_pool_remove(&object_pool, removed_handle) // Setup: get must report it missing.

	// When
	removed_object, removed_ok := object_pool_get(&object_pool, removed_handle)
	never_object, never_ok := object_pool_get(&object_pool, {idx = 9999})

	// Then
	testing.expect_value(t, removed_object, (^Test_Object)(nil))
	testing.expect_value(t, removed_ok, false)
	testing.expect_value(t, never_object, (^Test_Object)(nil))
	testing.expect_value(t, never_ok, false)
}

@(test)
object_pool_get_allows_mutation :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handle, _ := object_pool_add(&object_pool, Test_Object{value = 1})

	// When
	object, _ := object_pool_get(&object_pool, handle)
	object.value = 99
	fetched, _ := object_pool_get(&object_pool, handle)

	// Then
	testing.expect_value(t, fetched.value, 99)
}

@(test)
object_pool_len_tracks_live_objects :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handles: [3]Object_Handle
	for i in 0 ..< 3 {
		handles[i], _ = object_pool_add(&object_pool, Test_Object{value = i})
	}

	// When
	len_before := object_pool_len(object_pool)
	_, _ = object_pool_remove(&object_pool, handles[1]) // Setup: len must drop by one.
	len_after := object_pool_len(object_pool)

	// Then
	testing.expect_value(t, len_before, 3)
	testing.expect_value(t, len_after, 2)
}

@(test)
object_pool_cap_at_least_len :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)

	// When
	max_cap := uint(0)
	for i in 0 ..< 40 {
		_, _ = object_pool_add(&object_pool, Test_Object{value = i}) // Fill only; the handle is unused.
		cap := object_pool_cap(object_pool)
		len := object_pool_len(object_pool)
		testing.expect(t, cap >= len, "cap should be at least len")
		if cap > max_cap {
			max_cap = cap
		}
	}

	// Then
	testing.expect(t, max_cap > 32, "cap should grow past the initial chunks")
	testing.expect_value(t, object_pool_len(object_pool), 40)
}

@(test)
object_pool_iterate_empty :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)

	// When
	count := 0
	it := object_pool_iterator_make(&object_pool)
	for _ in object_pool_iterate(&it) {
		count += 1
	}

	// Then
	testing.expect_value(t, count, 0)
}

@(test)
object_pool_iterate_all_objects :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handles: [3]Object_Handle
	for i in 0 ..< 3 {
		handles[i], _ = object_pool_add(&object_pool, Test_Object{value = i * 10})
	}

	// When
	count := 0
	sum := 0
	it := object_pool_iterator_make(&object_pool)
	for object, handle in object_pool_iterate(&it) {
		count += 1
		sum += object.value
		fetched, ok := object_pool_get(&object_pool, handle)
		testing.expect_value(t, ok, true)
		testing.expect_value(t, fetched, object)
	}

	// Then
	testing.expect_value(t, count, 3)
	testing.expect_value(t, sum, 30)
}

@(test)
object_pool_iterate_skips_removed :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handles: [3]Object_Handle
	for i in 0 ..< 3 {
		handles[i], _ = object_pool_add(&object_pool, Test_Object{value = i * 10})
	}
	_, _ = object_pool_remove(&object_pool, handles[1]) // Setup: the iterator must skip it.

	// When
	count := 0
	sum := 0
	it := object_pool_iterator_make(&object_pool)
	for object in object_pool_iterate(&it) {
		count += 1
		sum += object.value
	}

	// Then
	testing.expect_value(t, count, 2)
	testing.expect_value(t, sum, 20)
}

@(test)
object_pool_clear_invalidates_stale_handles :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})

	// When
	object_pool_clear(&object_pool)

	// Then
	testing.expect_value(t, object_pool_is_valid(&object_pool, handle), false)
	_, ok := object_pool_get(&object_pool, handle)
	testing.expect_value(t, ok, false)
}

@(test)
object_pool_clear_empties_pool :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	for i in 0 ..< 3 {
		_, _ = object_pool_add(&object_pool, Test_Object{value = i}) // Fill only; clear tests the count.
	}
	len_before := object_pool_len(object_pool)
	cap_before := object_pool_cap(object_pool)

	// When
	object_pool_clear(&object_pool)
	len_after := object_pool_len(object_pool)
	cap_after := object_pool_cap(object_pool)

	// Then
	testing.expect_value(t, len_before, 3)
	testing.expect_value(t, len_after, 0)
	testing.expect_value(t, cap_after, cap_before)
}

@(test)
object_pool_add_after_clear :: proc(t: ^testing.T) {
	// Given
	object_pool: Test_Object_Pool
	object_pool_init(&object_pool, context.allocator)
	defer object_pool_destroy(&object_pool)
	for i in 0 ..< 3 {
		_, _ = object_pool_add(&object_pool, Test_Object{value = i}) // Fill only; clear tests the count.
	}
	object_pool_clear(&object_pool)

	// When
	handle, _ := object_pool_add(&object_pool, Test_Object{value = 42})

	// Then
	testing.expect_value(t, object_pool_len(object_pool), 1)
	object, ok := object_pool_get(&object_pool, handle)
	testing.expect_value(t, ok, true)
	testing.expect_value(t, object.value, 42)
}
