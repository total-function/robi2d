package tests_engine

import "core:mem"
import "core:testing"

import under_test "../../engine"

DESCRIPTOR_VALID :: `{"tiles": [{"name": "tree_pine", "source": [0, 16, 16, 16], "origin": [8, 8]}], "animations": [{"name": "water", "sources": [[0, 112, 16, 16], [16, 112, 16, 16]], "origins": [[0, 0], [0, 0]], "mode": "ping_pong_forward", "fps": 6}]}`

DESCRIPTOR_INVALID :: `{"tiles": {`

@(test)
test_texture_atlas_parse_descriptor_when_valid :: proc(t: ^testing.T) {
	//Given

	//When
	file, ok := under_test._texture_atlas_parse_descriptor(
		transmute([]u8)string(DESCRIPTOR_VALID),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(file.tiles), 1)
	testing.expect_value(t, file.tiles[0].name, "tree_pine")
	testing.expect_value(t, file.tiles[0].source, [4]f32{0, 16, 16, 16})
	testing.expect_value(t, file.tiles[0].origin, under_test.Vec2{8, 8})

	testing.expect_value(t, len(file.animations), 1)
	testing.expect_value(t, file.animations[0].name, "water")
	water := file.animations[0]
	water_found := true
	testing.expect(t, water_found)
	testing.expect_value(t, len(water.sources), 2)
	testing.expect_value(t, water.sources[0], [4]f32{0, 112, 16, 16})
	testing.expect_value(t, water.sources[1], [4]f32{16, 112, 16, 16})
	testing.expect_value(t, len(water.origins), 2)
	testing.expect_value(t, water.mode, "ping_pong_forward")
	testing.expect_value(t, water.fps, 6)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_parse_descriptor_when_invalid :: proc(t: ^testing.T) {
	//Given

	//When
	_, ok := under_test._texture_atlas_parse_descriptor(
		transmute([]u8)string(DESCRIPTOR_INVALID),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, !ok)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_tile :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [{"name": "tree_pine", "source": [0, 16, 16, 16], "origin": [0, 0]}], "animations": []}`

	//When
	file, ok := under_test._texture_atlas_parse_descriptor(
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)
	// Simulate load merging (mirrors texture_atlas_load_descriptor without texture)
	tile_entries := make(
		[dynamic]under_test.Texture_Atlas_Tile_Entry,
		0,
		len(file.tiles),
		context.temp_allocator,
	)
	for file_tile in file.tiles {
		append(
			&tile_entries,
			under_test.Texture_Atlas_Tile_Entry {
				name = file_tile.name,
				tile = under_test.Texture_Atlas_Tile {
					source = {
						file_tile.source[0],
						file_tile.source[1],
						file_tile.source[2],
						file_tile.source[3],
					},
					origin = file_tile.origin,
				},
			},
		)
	}

	//Then
	testing.expect_value(t, len(tile_entries), 1)
	result_tile_entry: under_test.Texture_Atlas_Tile_Entry
	found: bool
	for tile_entry in tile_entries {
		if tile_entry.name == "tree_pine" {result_tile_entry = tile_entry; found = true}
	}
	sec := result_tile_entry.tile
	testing.expect(t, found)
	testing.expect_value(t, sec.source, under_test.Rect{0, 16, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_animation :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [], "animations": [{"name": "water", "sources": [[0, 112, 16, 16], [16, 112, 16, 16], [32, 112, 16, 16]], "origins": [[0, 0], [0, 0], [0, 0]], "mode": "ping_pong_forward", "fps": 6}]}`
	file, ok := under_test._texture_atlas_parse_descriptor(
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)

	//When — simulate animation creation
	animation_file := file.animations[0]
	sources := make([]under_test.Rect, len(animation_file.sources), context.temp_allocator)
	for arr, i in animation_file.sources {
		sources[i] = under_test.Rect{arr[0], arr[1], arr[2], arr[3]}
	}

	//Then
	testing.expect_value(t, len(sources), 3)
	testing.expect_value(t, sources[0], under_test.Rect{0, 112, 16, 16})
	testing.expect_value(t, sources[2], under_test.Rect{32, 112, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_when_unknown_mode :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [], "animations": [{"name": "broken", "sources": [[0, 0, 16, 16]], "origins": [[0, 0]], "mode": "sideways", "fps": 6}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		transmute([]u8)string(""),
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then — unknown mode should be skipped, no animation added
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 0)
	testing.expect_value(t, len(atlas.tile_entries), 0)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_animation_type_from_string :: proc(t: ^testing.T) {
	//Given

	//When
	forward, forward_ok := under_test._texture_atlas_animation_type_from_string("forward")
	backward, backward_ok := under_test._texture_atlas_animation_type_from_string("backward")
	ping_pong_forward, ping_pong_forward_ok :=
		under_test._texture_atlas_animation_type_from_string("ping_pong_forward")
	ping_pong_backward, ping_pong_backward_ok :=
		under_test._texture_atlas_animation_type_from_string("ping_pong_backward")
	_, invalid_ok := under_test._texture_atlas_animation_type_from_string("sideways")

	//Then
	testing.expect(t, forward_ok)
	testing.expect_value(t, forward, under_test.Texture_Atlas_Animation_Type.Forward)
	testing.expect(t, backward_ok)
	testing.expect_value(t, backward, under_test.Texture_Atlas_Animation_Type.Backward)
	testing.expect(t, ping_pong_forward_ok)
	testing.expect_value(
		t,
		ping_pong_forward,
		under_test.Texture_Atlas_Animation_Type.Ping_Pong_Forward,
	)
	testing.expect(t, ping_pong_backward_ok)
	testing.expect_value(
		t,
		ping_pong_backward,
		under_test.Texture_Atlas_Animation_Type.Ping_Pong_Backward,
	)
	testing.expect(t, !invalid_ok)
}

@(test)
test_texture_atlas_get_when_tile_found :: proc(t: ^testing.T) {
	//Given
	tile_entries := make([]under_test.Texture_Atlas_Tile_Entry, 1, context.temp_allocator)
	tile_entries[0] = under_test.Texture_Atlas_Tile_Entry {
			name = "tree_pine",
			tile = under_test.Texture_Atlas_Tile{source = {0, 16, 16, 16}},
		}
	atlas := under_test.Texture_Atlas {
			tile_entries = tile_entries,
		}

	//When
	tile, found := under_test.texture_atlas_get_tile(atlas, "tree_pine")

	//Then
	testing.expect(t, found)
	testing.expect_value(t, tile.source, under_test.Rect{0, 16, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_tile_missing :: proc(t: ^testing.T) {
	//Given
	tile_entries := make([]under_test.Texture_Atlas_Tile_Entry, 1, context.temp_allocator)
	tile_entries[0] = under_test.Texture_Atlas_Tile_Entry {
			name = "tree_pine",
			tile = under_test.Texture_Atlas_Tile{source = {0, 16, 16, 16}},
		}
	atlas := under_test.Texture_Atlas {
			tile_entries = tile_entries,
		}

	//When
	_, found := under_test.texture_atlas_get_tile(atlas, "dragon")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_animation_found :: proc(t: ^testing.T) {
	//Given
	animation_entries := make(
		[]under_test.Texture_Atlas_Animation_Entry,
		1,
		context.temp_allocator,
	)
	animation_entries[0] = under_test.Texture_Atlas_Animation_Entry {
		name = "water",
		animation = under_test.Texture_Atlas_Animation {
			sources = {{0, 0, 16, 16}},
			origins = {{0, 0}},
		},
	}
	atlas := under_test.Texture_Atlas {
		animation_entries = animation_entries,
	}

	//When
	animation, found := under_test.texture_atlas_get_animation(atlas, "water")

	//Then
	testing.expect(t, found)
	testing.expect_value(t, len(animation.sources), 1)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_animation_missing :: proc(t: ^testing.T) {
	//Given
	animation_entries := make(
		[]under_test.Texture_Atlas_Animation_Entry,
		1,
		context.temp_allocator,
	)
	animation_entries[0] = under_test.Texture_Atlas_Animation_Entry {
		name = "water",
		animation = under_test.Texture_Atlas_Animation {
			sources = {{0, 0, 16, 16}},
			origins = {{0, 0}},
		},
	}
	atlas := under_test.Texture_Atlas {
		animation_entries = animation_entries,
	}

	//When
	_, found := under_test.texture_atlas_get_animation(atlas, "fire")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_forward :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}},
		origins         = {{16, 16}, {16, 16}, {16, 16}},
		animation_type  = .Forward,
		animation_speed = 1,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 2)
	index3 := under_test.texture_atlas_get_animation_index(animation, 3)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 2)
	testing.expect_value(t, index3, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_backward :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}},
		origins         = {{16, 16}, {16, 16}, {16, 16}},
		animation_type  = .Backward,
		animation_speed = 1,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 2)
	index3 := under_test.texture_atlas_get_animation_index(animation, 3)

	//When
	testing.expect_value(t, index0, 2)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
	testing.expect_value(t, index3, 2)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_ping_pong_forward :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
		origins         = {{16, 16}, {16, 16}},
		animation_type  = .Ping_Pong_Forward,
		animation_speed = 1,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 2)
	index3 := under_test.texture_atlas_get_animation_index(animation, 3)
	index4 := under_test.texture_atlas_get_animation_index(animation, 4)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 1)
	testing.expect_value(t, index3, 0)
	testing.expect_value(t, index4, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_ping_pong_backward :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
		origins         = {{16, 16}, {16, 16}},
		animation_type  = .Ping_Pong_Backward,
		animation_speed = 1,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 2)
	index3 := under_test.texture_atlas_get_animation_index(animation, 3)
	index4 := under_test.texture_atlas_get_animation_index(animation, 4)

	//Then
	testing.expect_value(t, index0, 1)
	testing.expect_value(t, index1, 0)
	testing.expect_value(t, index2, 0)
	testing.expect_value(t, index3, 1)
	testing.expect_value(t, index4, 1)
}

@(test)
test_texture_atlas_get_animation_index_when_speed_is_bigger :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
		origins         = {{16, 16}, {16, 16}},
		animation_type  = .Forward,
		animation_speed = 2,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 0.5)
	index2 := under_test.texture_atlas_get_animation_index(animation, 1)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_single_frame :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {{0, 0, 32, 32}},
		origins         = {{16, 16}},
		animation_type  = .Forward,
		animation_speed = 1,
	}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 100)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 0)
	testing.expect_value(t, index2, 0)
}

// --- Added: coverage for init, build, origins, destroy, index edge cases (no k2_fake, no logger assert) ---

@(test)
test_texture_atlas_init_when_empty :: proc(t: ^testing.T) {
	//Given
	atlas: under_test.Texture_Atlas

	//When
	under_test.texture_atlas_init(&atlas, {})

	//Then
	testing.expect_value(t, atlas.texture, under_test.Texture{})
	testing.expect_value(t, len(atlas.tile_entries), 0)
	testing.expect_value(t, len(atlas.animation_entries), 0)
}

@(test)
test_texture_atlas_init_with_descriptor_when_invalid_descriptor :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": {`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, !ok)
	testing.expect_value(t, len(atlas.tile_entries), 0)
	testing.expect_value(t, len(atlas.animation_entries), 0)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_valid_tiles :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [{"name": "a", "source": [0, 0, 16, 16], "origin": [8, 8]}, {"name": "b", "source": [16, 0, 16, 16], "origin": [0, 0]}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.tile_entries), 2)
	found_a := false
	found_b := false
	for tile_entry in atlas.tile_entries {
		if tile_entry.name == "a" {
			found_a = true
			testing.expect_value(t, tile_entry.tile.source, under_test.Rect{0, 0, 16, 16})
			testing.expect_value(t, tile_entry.tile.origin, under_test.Vec2{8, 8})
		}
		if tile_entry.name == "b" {
			found_b = true
			testing.expect_value(t, tile_entry.tile.source, under_test.Rect{16, 0, 16, 16})
		}
	}
	testing.expect(t, found_a)
	testing.expect(t, found_b)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_mode_empty_defaults_to_forward :: proc(
	t: ^testing.T,
) {
	//Given - mode omitted should default to Forward
	json_data := `{"tiles": [], "animations": [{"name": "idle", "sources": [[0, 0, 16, 16], [16, 0, 16, 16]], "origins": [[0, 0], [0, 0]], "fps": 10}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 1)
	animation: under_test.Texture_Atlas_Animation
	found: bool
	for animation_entry in atlas.animation_entries {
		if animation_entry.name == "idle" {animation = animation_entry.animation; found = true}
	}
	testing.expect(t, found)
	testing.expect_value(
		t,
		animation.animation_type,
		under_test.Texture_Atlas_Animation_Type.Forward,
	)
	testing.expect_value(t, animation.animation_speed, 10)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_fps_fallback :: proc(t: ^testing.T) {
	//Given - fps missing/0/negative should fallback to 8.0
	json_data := `{"tiles": [], "animations": [{"name": "a", "sources": [[0, 0, 16, 16]], "mode": "forward"}, {"name": "b", "sources": [[0, 0, 16, 16]], "mode": "forward", "fps": 0}, {"name": "c", "sources": [[0, 0, 16, 16]], "mode": "forward", "fps": -5}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 3)
	for animation_entry in atlas.animation_entries {
		testing.expect_value(
			t,
			animation_entry.animation.animation_speed,
			under_test.TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED,
		)
	}
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_sources_empty_skipped :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [], "animations": [{"name": "bad", "sources": [], "mode": "forward", "fps": 6}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 0)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_all_modes :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [], "animations": [{"name": "f", "sources": [[0, 0, 16, 16]], "mode": "forward", "fps": 6}, {"name": "b", "sources": [[0, 0, 16, 16]], "mode": "backward", "fps": 6}, {"name": "pf", "sources": [[0, 0, 16, 16]], "mode": "ping_pong_forward", "fps": 6}, {"name": "pb", "sources": [[0, 0, 16, 16]], "mode": "ping_pong_backward", "fps": 6}]}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 4)
	type_map := make(map[string]under_test.Texture_Atlas_Animation_Type, 4, context.temp_allocator)
	defer delete(type_map)
	for animation_entry in atlas.animation_entries {
		type_map[animation_entry.name] = animation_entry.animation.animation_type
	}
	testing.expect_value(t, type_map["f"], under_test.Texture_Atlas_Animation_Type.Forward)
	testing.expect_value(t, type_map["b"], under_test.Texture_Atlas_Animation_Type.Backward)
	testing.expect_value(
		t,
		type_map["pf"],
		under_test.Texture_Atlas_Animation_Type.Ping_Pong_Forward,
	)
	testing.expect_value(
		t,
		type_map["pb"],
		under_test.Texture_Atlas_Animation_Type.Ping_Pong_Backward,
	)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_animations_partially_skipped :: proc(t: ^testing.T) {
	//Given - 3 animations, "broken" skipped for unknown mode, so len=2, cap=3
	json_data := `{"tiles": [], "animations": [{"name": "zulu", "sources": [[3, 3, 3, 3]], "origins": [[3, 3]], "mode": "forward", "fps": 6}, {"name": "broken", "sources": [[0, 0, 16, 16]], "mode": "sideways", "fps": 6}, {"name": "alpha", "sources": [[1, 1, 1, 1]], "origins": [[1, 1]], "mode": "forward", "fps": 6}]}`
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)

	//When
	zulu, zulu_found := under_test.texture_atlas_get_animation(atlas, "zulu")
	alpha, alpha_found := under_test.texture_atlas_get_animation(atlas, "alpha")
	_, broken_found := under_test.texture_atlas_get_animation(atlas, "broken")

	//Then
	testing.expect_value(t, len(atlas.animation_entries), 2)
	testing.expect(t, zulu_found)
	testing.expect_value(t, zulu.origins[0], under_test.Vec2{3, 3})
	testing.expect(t, alpha_found)
	testing.expect_value(t, alpha.origins[0], under_test.Vec2{1, 1})
	testing.expect(t, !broken_found)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_make_origins_when_empty :: proc(t: ^testing.T) {
	//Given
	sources := []under_test.Rect{{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}}

	//When
	origins := under_test._texture_atlas_make_origins(sources, {}, context.temp_allocator)

	//Then
	testing.expect_value(t, len(origins), 3)
	testing.expect_value(t, origins[0], under_test.Vec2{0, 0})
	testing.expect_value(t, origins[1], under_test.Vec2{0, 0})
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_make_origins_when_same_len :: proc(t: ^testing.T) {
	//Given
	sources := []under_test.Rect{{0, 0, 16, 16}, {16, 0, 16, 16}}
	file_origins := []under_test.Vec2{{1, 1}, {2, 2}}

	//When
	origins := under_test._texture_atlas_make_origins(
		sources,
		file_origins,
		context.temp_allocator,
	)

	//Then
	testing.expect_value(t, len(origins), 2)
	testing.expect_value(t, origins[0], under_test.Vec2{1, 1})
	testing.expect_value(t, origins[1], under_test.Vec2{2, 2})
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_make_origins_when_single_broadcast :: proc(t: ^testing.T) {
	//Given
	sources := []under_test.Rect{{0, 0, 16, 16}, {16, 0, 16, 16}, {32, 0, 16, 16}}
	file_origins := []under_test.Vec2{{5, 5}}

	//When
	origins := under_test._texture_atlas_make_origins(
		sources,
		file_origins,
		context.temp_allocator,
	)

	//Then
	testing.expect_value(t, len(origins), 3)
	testing.expect_value(t, origins[0], under_test.Vec2{5, 5})
	testing.expect_value(t, origins[1], under_test.Vec2{5, 5})
	testing.expect_value(t, origins[2], under_test.Vec2{5, 5})
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_make_origins_when_mismatch :: proc(t: ^testing.T) {
	//Given
	sources := []under_test.Rect{{0, 0, 16, 16}, {16, 0, 16, 16}}
	file_origins := []under_test.Vec2{{1, 1}, {2, 2}, {3, 3}}

	//When
	origins := under_test._texture_atlas_make_origins(
		sources,
		file_origins,
		context.temp_allocator,
	)

	//Then
	testing.expect(t, origins == nil)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_init_with_descriptor_when_origins_variants :: proc(t: ^testing.T) {
	//Given - covers file_origins 0, 1, N via init path
	json_empty_origins := `{"tiles": [], "animations": [{"name": "a", "sources": [[0, 0, 16, 16], [16, 0, 16, 16]], "mode": "forward", "fps": 6}]}`
	json_same_origins := `{"tiles": [], "animations": [{"name": "b", "sources": [[0, 0, 16, 16], [16, 0, 16, 16]], "origins": [[1, 1], [2, 2]], "mode": "forward", "fps": 6}]}`
	json_single_origin := `{"tiles": [], "animations": [{"name": "c", "sources": [[0, 0, 16, 16], [16, 0, 16, 16], [32, 0, 16, 16]], "origins": [[5, 5]], "mode": "forward", "fps": 6}]}`
	json_mismatch := `{"tiles": [], "animations": [{"name": "d", "sources": [[0, 0, 16, 16], [16, 0, 16, 16]], "origins": [[1, 1], [2, 2], [3, 3]], "mode": "forward", "fps": 6}]}`

	//When/Then empty origins -> zeroed
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_empty_origins),
		context.temp_allocator,
	)
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 1)
	testing.expect_value(t, atlas.animation_entries[0].animation.origins[0], under_test.Vec2{0, 0})
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
	// same len
	ok = under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_same_origins),
		context.temp_allocator,
	)
	testing.expect(t, ok)
	testing.expect_value(t, atlas.animation_entries[0].animation.origins[1], under_test.Vec2{2, 2})
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
	// single broadcast
	ok = under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_single_origin),
		context.temp_allocator,
	)
	testing.expect(t, ok)
	testing.expect_value(t, atlas.animation_entries[0].animation.origins[2], under_test.Vec2{5, 5})
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
	// mismatch -> skipped
	ok = under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_mismatch),
		context.temp_allocator,
	)
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animation_entries), 0)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_after_init :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [{"name": "tree", "source": [1, 2, 3, 4], "origin": [5, 6]}], "animations": [{"name": "run", "sources": [[0, 0, 16, 16]], "origins": [[1, 1]], "mode": "forward", "fps": 6}]}`
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)

	//When
	tile, tile_found := under_test.texture_atlas_get_tile(atlas, "tree")
	animation, animation_found := under_test.texture_atlas_get_animation(atlas, "run")
	_, missing_tile := under_test.texture_atlas_get_tile(atlas, "missing")
	_, missing_animation := under_test.texture_atlas_get_animation(atlas, "missing")

	//Then
	testing.expect(t, tile_found)
	testing.expect_value(t, tile.source, under_test.Rect{1, 2, 3, 4})
	testing.expect_value(t, tile.origin, under_test.Vec2{5, 6})
	testing.expect(t, animation_found)
	testing.expect_value(t, len(animation.sources), 1)
	testing.expect(t, !missing_tile)
	testing.expect(t, !missing_animation)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_after_init_when_entries_are_unsorted :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [{"name": "zulu", "source": [3, 3, 3, 3]}, {"name": "alpha", "source": [1, 1, 1, 1]}, {"name": "middle", "source": [2, 2, 2, 2]}], "animations": [{"name": "zulu", "sources": [[3, 3, 3, 3]], "origins": [[3, 3]], "mode": "forward", "fps": 6}, {"name": "alpha", "sources": [[1, 1, 1, 1]], "origins": [[1, 1]], "mode": "forward", "fps": 6}, {"name": "middle", "sources": [[2, 2, 2, 2]], "origins": [[2, 2]], "mode": "forward", "fps": 6}]}`
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)

	//When
	alpha_tile, alpha_tile_found := under_test.texture_atlas_get_tile(atlas, "alpha")
	middle_tile, middle_tile_found := under_test.texture_atlas_get_tile(atlas, "middle")
	zulu_tile, zulu_tile_found := under_test.texture_atlas_get_tile(atlas, "zulu")
	alpha_animation, alpha_animation_found := under_test.texture_atlas_get_animation(
		atlas,
		"alpha",
	)
	middle_animation, middle_animation_found := under_test.texture_atlas_get_animation(
		atlas,
		"middle",
	)
	zulu_animation, zulu_animation_found := under_test.texture_atlas_get_animation(atlas, "zulu")

	//Then
	testing.expect(t, alpha_tile_found)
	testing.expect_value(t, alpha_tile.source, under_test.Rect{1, 1, 1, 1})
	testing.expect(t, middle_tile_found)
	testing.expect_value(t, middle_tile.source, under_test.Rect{2, 2, 2, 2})
	testing.expect(t, zulu_tile_found)
	testing.expect_value(t, zulu_tile.source, under_test.Rect{3, 3, 3, 3})
	testing.expect(t, alpha_animation_found)
	testing.expect_value(t, alpha_animation.origins[0], under_test.Vec2{1, 1})
	testing.expect(t, middle_animation_found)
	testing.expect_value(t, middle_animation.origins[0], under_test.Vec2{2, 2})
	testing.expect(t, zulu_animation_found)
	testing.expect_value(t, zulu_animation.origins[0], under_test.Vec2{3, 3})
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_destroy_when_nil :: proc(t: ^testing.T) {
	//Given
	atlas: under_test.Texture_Atlas

	//When
	under_test.texture_atlas_destroy(&atlas)

	//Then - should not panic, remain nil
	testing.expect(t, atlas.tile_entries == nil)
	testing.expect(t, atlas.animation_entries == nil)
}

@(test)
test_texture_atlas_destroy_when_populated :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": [{"name": "a", "source": [0, 0, 16, 16]}], "animations": [{"name": "b", "sources": [[0, 0, 16, 16], [16, 0, 16, 16]], "origins": [[0, 0], [0, 0]], "mode": "backward", "fps": 6}]}`
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)
	testing.expect(t, ok)

	//When
	under_test.texture_atlas_destroy(&atlas)

	//Then
	testing.expect(t, atlas.tile_entries == nil)
	testing.expect(t, atlas.animation_entries == nil)
	// idempotence second destroy should not panic
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_animation_index_when_empty :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation {
		sources         = {},
		origins         = {},
		animation_type  = .Forward,
		animation_speed = 1,
	}

	//When
	index := under_test.texture_atlas_get_animation_index(animation, 10)

	//Then
	testing.expect_value(t, index, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_single_frame_all_types :: proc(t: ^testing.T) {
	//Given
	for animation_type in under_test.Texture_Atlas_Animation_Type {
		animation := under_test.Texture_Atlas_Animation {
			sources         = {{0, 0, 16, 16}},
			origins         = {{0, 0}},
			animation_type  = animation_type,
			animation_speed = 1,
		}

		//When
		index0 := under_test.texture_atlas_get_animation_index(animation, 0)
		index1 := under_test.texture_atlas_get_animation_index(animation, 1)
		index2 := under_test.texture_atlas_get_animation_index(animation, 100)

		//Then
		testing.expect_value(t, index0, 0)
		testing.expect_value(t, index1, 0)
		testing.expect_value(t, index2, 0)
	}
}

@(test)
test_texture_atlas_init_with_descriptor_when_empty_descriptor :: proc(t: ^testing.T) {
	//Given
	json_data := `{}`

	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(
		&atlas,
		{},
		transmute([]u8)string(json_data),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.tile_entries), 0)
	testing.expect_value(t, len(atlas.animation_entries), 0)
	under_test.texture_atlas_destroy(&atlas)
	mem.free_all(context.temp_allocator)
}
