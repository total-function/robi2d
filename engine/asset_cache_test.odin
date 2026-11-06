#+build !js
package engine

import "core:strings"
import "core:testing"

@(private)
Asset_Cache_Test_Loader :: struct {
	load_count:    int,
	destroy_count: int,
	fail:          bool,
}

@(private)
_asset_cache_test_ops :: proc(state: ^Asset_Cache_Test_Loader) -> _Asset_Cache_Ops {
	return {
		load = _asset_cache_test_load,
		load_data = state,
		destroy = _asset_cache_test_destroy,
		destroy_data = state,
	}
}

@(private)
_asset_cache_test_load :: proc(
	user_data: rawptr,
	path: string,
) -> (
	value: Asset_Value,
	err: Asset_Error,
) {
	state := (^Asset_Cache_Test_Loader)(user_data)
	state.load_count += 1
	if state.fail {
		return {}, Asset_Error{kind = .Invalid_Data, path = path}
	}
	return Asset_Value(Texture{width = state.load_count}), {}
}

@(private)
_asset_cache_test_destroy :: proc(user_data: rawptr, _: Asset_Value) {
	state := (^Asset_Cache_Test_Loader)(user_data)
	state.destroy_count += 1
}

@(test)
asset_cache_load_when_path_repeats_returns_one_entry :: proc(t: ^testing.T) {
	// Given
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)

	// When the same path loads twice
	first, first_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	second, second_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)

	// Then one resource is loaded and both calls see it
	testing.expect(t, asset_error_ok(first_err), "expected the first load to succeed")
	testing.expect(t, asset_error_ok(second_err), "expected the second load to succeed")
	testing.expect_value(t, state.load_count, 1)
	testing.expect_value(t, first.(Texture).width, second.(Texture).width)
	testing.expect_value(t, len(cache.entries), 1)
	entry := cache.entries[Asset_Cache_Key{kind = .Texture, path = "a.png"}]
	testing.expect_value(t, entry.ref_count, 2)
}

@(test)
asset_cache_release_when_last_reference_frees_once :: proc(t: ^testing.T) {
	// Given a path loaded twice
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)
	_, first_load_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	_, second_load_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	testing.expect(t, asset_error_ok(first_load_err), "expected the first setup load to succeed")
	testing.expect(t, asset_error_ok(second_load_err), "expected the second setup load to succeed")

	// When the first reference is released
	released_first := asset_cache_release(&cache, "a.png", .Texture)

	// Then the resource stays and the entry is still there
	testing.expect(t, !released_first, "expected the first release to keep the resource")
	testing.expect_value(t, state.destroy_count, 0)
	testing.expect_value(t, len(cache.entries), 1)

	// When the last reference is released
	released_second := asset_cache_release(&cache, "a.png", .Texture)

	// Then the resource is freed and the entry is gone
	testing.expect(t, released_second, "expected the last release to free the resource")
	testing.expect_value(t, state.destroy_count, 1)
	testing.expect_value(t, len(cache.entries), 0)
}

@(test)
asset_cache_load_when_loader_fails_is_not_cached :: proc(t: ^testing.T) {
	// Given a loader that fails
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader {
		fail = true,
	}
	ops := _asset_cache_test_ops(&state)

	// When the same path loads twice
	_, first_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	_, second_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)

	// Then both calls report the failure and the loader runs again
	testing.expect_value(t, first_err.kind, Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, second_err.kind, Asset_Error_Kind.Invalid_Data)
	testing.expect_value(t, state.load_count, 2)
	testing.expect_value(t, len(cache.entries), 0)
}

@(test)
asset_cache_load_when_kind_differs_returns_two_entries :: proc(t: ^testing.T) {
	// Given
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)

	// When the same path loads as two kinds
	_, texture_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	_, clip_err := _asset_cache_acquire(&cache, .Audio_Clip, "a.png", ops)

	// Then each kind gets its own resource
	testing.expect(t, asset_error_ok(texture_err), "expected the texture load to succeed")
	testing.expect(t, asset_error_ok(clip_err), "expected the clip load to succeed")
	testing.expect_value(t, state.load_count, 2)
	testing.expect_value(t, len(cache.entries), 2)
}

@(test)
asset_cache_destroy_frees_every_entry :: proc(t: ^testing.T) {
	// Given two cached paths
	cache: Asset_Cache
	asset_cache_init(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)
	_, first_load_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	_, second_load_err := _asset_cache_acquire(&cache, .Texture, "b.png", ops)
	testing.expect(t, asset_error_ok(first_load_err), "expected the first setup load to succeed")
	testing.expect(t, asset_error_ok(second_load_err), "expected the second setup load to succeed")

	// When the cache is destroyed with references still open
	asset_cache_destroy(&cache)

	// Then every resource and key is freed
	testing.expect_value(t, state.destroy_count, 2)
	testing.expect_value(t, len(cache.entries), 0)
}

@(test)
asset_cache_key_when_strings_differ_but_content_matches :: proc(t: ^testing.T) {
	// Given a path held in temporary memory
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)
	path := strings.concatenate({"a", ".png"}, context.temp_allocator)
	_, load_err := _asset_cache_acquire(&cache, .Texture, path, ops)
	testing.expect(t, asset_error_ok(load_err), "expected the setup load to succeed")

	// When the cache is queried with an equal string from another allocation
	_, found := cache.entries[Asset_Cache_Key{kind = .Texture, path = "a.png"}]

	// Then the key matches by content, so release works with any equal string
	testing.expect(t, found, "expected the cache key to match by content")
	testing.expect(
		t,
		asset_cache_release(&cache, "a.png", .Texture),
		"expected release by an equal string to free the entry",
	)
}

@(test)
asset_cache_shader_path_when_fragment_differs_makes_a_new_key :: proc(t: ^testing.T) {
	// Given two shader pairs with the same vertex file
	key_a := _asset_cache_shader_path("a.vert", "a.frag", context.temp_allocator)
	key_b := _asset_cache_shader_path("a.vert", "b.frag", context.temp_allocator)

	// Then the pairs get different keys, and equal pairs get the same key
	testing.expect(t, key_a != key_b, "expected different fragment paths to make different keys")
	testing.expect(
		t,
		key_a == _asset_cache_shader_path("a.vert", "a.frag", context.temp_allocator),
		"expected equal pairs to make equal keys",
	)
}

@(test)
asset_cache_release_when_shader_kind_is_rejected :: proc(t: ^testing.T) {
	// Given an empty cache
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)

	// When a caller releases a shader through the generic release
	released := asset_cache_release(&cache, "a.vert", .Shader)

	// Then the call is refused so the two shader paths cannot drift apart
	testing.expect(t, !released, "expected the generic release to refuse a shader")
}

@(test)
asset_cache_load_when_options_differ_is_rejected :: proc(t: ^testing.T) {
	// Given a path cached with one set of load options
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)
	_, first_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops, 1)

	// When the same path loads with other options
	_, second_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops, 2)

	// Then the load is rejected instead of returning the wrong resource
	testing.expect(t, asset_error_ok(first_err), "expected the first load to succeed")
	testing.expect_value(t, second_err.kind, Asset_Error_Kind.Option_Mismatch)
	testing.expect_value(t, state.load_count, 1)
	entry := cache.entries[Asset_Cache_Key{kind = .Texture, path = "a.png"}]
	testing.expect_value(t, entry.ref_count, 1)
}

@(test)
asset_cache_release_removes_the_entry_and_its_key :: proc(t: ^testing.T) {
	// Given one cached entry
	cache: Asset_Cache
	asset_cache_init(&cache)
	defer asset_cache_destroy(&cache)
	state := Asset_Cache_Test_Loader{}
	ops := _asset_cache_test_ops(&state)
	_, load_err := _asset_cache_acquire(&cache, .Texture, "a.png", ops)
	testing.expect(t, asset_error_ok(load_err), "expected the load to succeed")

	// When the only reference is released
	released := asset_cache_release(&cache, "a.png", .Texture)

	// Then the map no longer holds the freed key
	testing.expect(t, released, "expected the release to free the resource")
	testing.expect_value(t, len(cache.entries), 0)
	testing.expect_value(t, state.destroy_count, 1)
}
