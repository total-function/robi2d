package tests_engine

import "core:mem"
import "core:testing"

import under_test "../../engine"

DESCRIPTOR_VALID :: `
{
	"tiles": {
		"tree_pine": {"source": [0, 16, 16, 16], "origin": [8, 8]}
	},
	"animations": {
		"water": {"sources": [[0, 112, 16, 16], [16, 112, 16, 16]], "origins": [[0, 0], [0, 0]], "mode": "ping_pong_forward", "fps": 6}
	}
}
`

DESCRIPTOR_INVALID :: `{"tiles": {`

@(test)
test_texture_atlas_parse_descriptor_when_valid :: proc(t: ^testing.T) {
	//Given
	//When
	file, ok := under_test._texture_atlas_parse_descriptor(transmute([]u8)string(DESCRIPTOR_VALID), context.temp_allocator)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, len(file.tiles), 1)
	tree_pine, found := file.tiles["tree_pine"]
	testing.expect(t, found)
	testing.expect_value(t, tree_pine.source, [4]f32{0, 16, 16, 16})
	testing.expect_value(t, tree_pine.origin, under_test.Vec2{8, 8})

	testing.expect_value(t, len(file.animations), 1)
	water, water_found := file.animations["water"]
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
	_, ok := under_test._texture_atlas_parse_descriptor(transmute([]u8)string(DESCRIPTOR_INVALID), context.temp_allocator)

	//Then
	testing.expect(t, !ok)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_tile :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": {"tree_pine": {"source": [0, 16, 16, 16], "origin": [0, 0]}}, "animations": {}}`
	//When
	file, ok := under_test._texture_atlas_parse_descriptor(transmute([]u8)string(json_data), context.temp_allocator)
	testing.expect(t, ok)
	// Simulate load merging (mirrors texture_atlas_load_descriptor without texture)
	tile_entries := make([dynamic]under_test.Texture_Atlas_Tile_Entry, 0, len(file.tiles), context.temp_allocator)
	for name, file_tile in file.tiles {
		append(&tile_entries, under_test.Texture_Atlas_Tile_Entry{name = name, tile = under_test.Texture_Atlas_Tile{source = {file_tile.source[0], file_tile.source[1], file_tile.source[2], file_tile.source[3]}, origin = file_tile.origin}})
	}
	//Then
	testing.expect_value(t, len(tile_entries), 1)
	result_tile_entry: under_test.Texture_Atlas_Tile_Entry
	found: bool
	for tile_entry in tile_entries {
		if tile_entry.name == "tree_pine" { result_tile_entry = tile_entry; found = true }
	}
	sec := result_tile_entry.tile
	testing.expect(t, found)
	testing.expect_value(t, sec.source, under_test.Rect{0, 16, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_animation :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": {}, "animations": {"water": {"sources": [[0, 112, 16, 16], [16, 112, 16, 16], [32, 112, 16, 16]], "origins": [[0,0],[0,0],[0,0]], "mode": "ping_pong_forward", "fps": 6}}}`
	file, ok := under_test._texture_atlas_parse_descriptor(transmute([]u8)string(json_data), context.temp_allocator)
	testing.expect(t, ok)
	//When — simulate animation creation
	animation_file := file.animations["water"]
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
	json_data := `{"tiles": {}, "animations": {"broken": {"sources": [[0,0,16,16]], "origins": [[0,0]], "mode": "sideways", "fps": 6}}}`
	//When
	atlas: under_test.Texture_Atlas
	ok := under_test.texture_atlas_init_with_descriptor(&atlas, transmute([]u8)string(""), transmute([]u8)string(json_data), context.temp_allocator)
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
	ping_pong_forward, ping_pong_forward_ok := under_test._texture_atlas_animation_type_from_string("ping_pong_forward")
	ping_pong_backward, ping_pong_backward_ok := under_test._texture_atlas_animation_type_from_string("ping_pong_backward")
	_, invalid_ok := under_test._texture_atlas_animation_type_from_string("sideways")

	//Then
	testing.expect(t, forward_ok)
	testing.expect_value(t, forward, under_test.Texture_Atlas_Animation_Type.Forward)
	testing.expect(t, backward_ok)
	testing.expect_value(t, backward, under_test.Texture_Atlas_Animation_Type.Backward)
	testing.expect(t, ping_pong_forward_ok)
	testing.expect_value(t, ping_pong_forward, under_test.Texture_Atlas_Animation_Type.Ping_Pong_Forward)
	testing.expect(t, ping_pong_backward_ok)
	testing.expect_value(t, ping_pong_backward, under_test.Texture_Atlas_Animation_Type.Ping_Pong_Backward)
	testing.expect(t, !invalid_ok)
}

@(test)
test_texture_atlas_get_when_tile_found :: proc(t: ^testing.T) {
	//Given
	tile_entries := make([]under_test.Texture_Atlas_Tile_Entry, 1, context.temp_allocator)
	tile_entries[0] = under_test.Texture_Atlas_Tile_Entry{name = "tree_pine", tile = under_test.Texture_Atlas_Tile{source = {0, 16, 16, 16}}}
	atlas := under_test.Texture_Atlas{tile_entries = tile_entries}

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
	tile_entries[0] = under_test.Texture_Atlas_Tile_Entry{name = "tree_pine", tile = under_test.Texture_Atlas_Tile{source = {0, 16, 16, 16}}}
	atlas := under_test.Texture_Atlas{tile_entries = tile_entries}

	//When
	_, found := under_test.texture_atlas_get_tile(atlas, "dragon")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_animation_found :: proc(t: ^testing.T) {
	//Given
	animation_entries := make([]under_test.Texture_Atlas_Animation_Entry, 1, context.temp_allocator)
	animation_entries[0] = under_test.Texture_Atlas_Animation_Entry{name = "water", animation = under_test.Texture_Atlas_Animation{sources = {{0,0,16,16}}, origins = {{0,0}}}}
	atlas := under_test.Texture_Atlas{animation_entries = animation_entries}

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
	animation_entries := make([]under_test.Texture_Atlas_Animation_Entry, 1, context.temp_allocator)
	animation_entries[0] = under_test.Texture_Atlas_Animation_Entry{name = "water", animation = under_test.Texture_Atlas_Animation{sources = {{0,0,16,16}}, origins = {{0,0}}}}
	atlas := under_test.Texture_Atlas{animation_entries = animation_entries}

	//When
	_, found := under_test.texture_atlas_get_animation(atlas, "fire")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_forward :: proc(t: ^testing.T) {
	//Given
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}}, origins = {{16, 16}, {16, 16}, {16, 16}}, animation_type = .Forward, animation_speed = 1}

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
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}}, origins = {{16, 16}, {16, 16}, {16, 16}}, animation_type = .Backward, animation_speed = 1}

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
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Ping_Pong_Forward, animation_speed = 1}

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
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Ping_Pong_Backward, animation_speed = 1}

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
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Forward, animation_speed = 2}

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
	animation := under_test.Texture_Atlas_Animation{sources = {{0, 0, 32, 32}}, origins = {{16, 16}}, animation_type = .Forward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(animation, 0)
	index1 := under_test.texture_atlas_get_animation_index(animation, 1)
	index2 := under_test.texture_atlas_get_animation_index(animation, 100)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 0)
	testing.expect_value(t, index2, 0)
}
