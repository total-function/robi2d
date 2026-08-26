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
	file, ok := under_test.texture_atlas_parse_descriptor(transmute([]u8)string(DESCRIPTOR_VALID), context.temp_allocator)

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
	_, ok := under_test.texture_atlas_parse_descriptor(transmute([]u8)string(DESCRIPTOR_INVALID), context.temp_allocator)

	//Then
	testing.expect(t, !ok)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_tile :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": {"tree_pine": {"source": [0, 16, 16, 16], "origin": [0, 0]}}, "animations": {}}`
	//When
	file, ok := under_test.texture_atlas_parse_descriptor(transmute([]u8)string(json_data), context.temp_allocator)
	testing.expect(t, ok)
	// Simulate load merging (mirrors texture_atlas_load_descriptor without texture)
	tiles := make(map[string]under_test.Texture_Atlas_Section_Static, len(file.tiles), context.temp_allocator)
	for name, ft in file.tiles {
		tiles[name] = under_test.Texture_Atlas_Section_Static{source = {ft.source[0], ft.source[1], ft.source[2], ft.source[3]}, origin = ft.origin}
	}
	//Then
	testing.expect_value(t, len(tiles), 1)
	sec, found := tiles["tree_pine"]
	testing.expect(t, found)
	testing.expect_value(t, sec.source, under_test.Rect{0, 16, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_load_when_animation :: proc(t: ^testing.T) {
	//Given
	json_data := `{"tiles": {}, "animations": {"water": {"sources": [[0, 112, 16, 16], [16, 112, 16, 16], [32, 112, 16, 16]], "origins": [[0,0],[0,0],[0,0]], "mode": "ping_pong_forward", "fps": 6}}}`
	file, ok := under_test.texture_atlas_parse_descriptor(transmute([]u8)string(json_data), context.temp_allocator)
	testing.expect(t, ok)
	//When — simulate animation creation
	anim_file := file.animations["water"]
	sources := make([]under_test.Rect, len(anim_file.sources), context.temp_allocator)
	for arr, i in anim_file.sources {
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
	ok := under_test.texture_atlas_load_descriptor(&atlas, transmute([]u8)string(""), transmute([]u8)string(json_data), context.temp_allocator)
	//Then — unknown mode should be skipped, no animation added
	testing.expect(t, ok)
	testing.expect_value(t, len(atlas.animations), 0)
	testing.expect_value(t, len(atlas.tiles), 0)
	under_test.texture_atlas_destroy(&atlas, context.temp_allocator)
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
	tiles := make(map[string]under_test.Texture_Atlas_Section_Static, 1, context.temp_allocator)
	tiles["tree_pine"] = under_test.Texture_Atlas_Section_Static{source = {0, 16, 16, 16}}
	atlas := under_test.Texture_Atlas{tiles = tiles}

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
	tiles := make(map[string]under_test.Texture_Atlas_Section_Static, 1, context.temp_allocator)
	tiles["tree_pine"] = under_test.Texture_Atlas_Section_Static{source = {0, 16, 16, 16}}
	atlas := under_test.Texture_Atlas{tiles = tiles}

	//When
	_, found := under_test.texture_atlas_get_tile(atlas, "dragon")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_animation_found :: proc(t: ^testing.T) {
	//Given
	anims := make(map[string]under_test.Texture_Atlas_Section_Animated, 1, context.temp_allocator)
	anims["water"] = under_test.Texture_Atlas_Section_Animated{sources = {{0,0,16,16}}, origins = {{0,0}}}
	atlas := under_test.Texture_Atlas{animations = anims}

	//When
	anim, found := under_test.texture_atlas_get_animation(atlas, "water")

	//Then
	testing.expect(t, found)
	testing.expect_value(t, len(anim.sources), 1)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_animation_missing :: proc(t: ^testing.T) {
	//Given
	anims := make(map[string]under_test.Texture_Atlas_Section_Animated, 1, context.temp_allocator)
	anims["water"] = under_test.Texture_Atlas_Section_Animated{sources = {{0,0,16,16}}, origins = {{0,0}}}
	atlas := under_test.Texture_Atlas{animations = anims}

	//When
	_, found := under_test.texture_atlas_get_animation(atlas, "fire")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_forward :: proc(t: ^testing.T) {
	//Given
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}}, origins = {{16, 16}, {16, 16}, {16, 16}}, animation_type = .Forward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 1)
	index2 := under_test.texture_atlas_get_animation_index(anim, 2)
	index3 := under_test.texture_atlas_get_animation_index(anim, 3)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 2)
	testing.expect_value(t, index3, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_backward :: proc(t: ^testing.T) {
	//Given
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}}, origins = {{16, 16}, {16, 16}, {16, 16}}, animation_type = .Backward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 1)
	index2 := under_test.texture_atlas_get_animation_index(anim, 2)
	index3 := under_test.texture_atlas_get_animation_index(anim, 3)

	//When
	testing.expect_value(t, index0, 2)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
	testing.expect_value(t, index3, 2)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_ping_pong_forward :: proc(t: ^testing.T) {
	//Given
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Ping_Pong_Forward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 1)
	index2 := under_test.texture_atlas_get_animation_index(anim, 2)
	index3 := under_test.texture_atlas_get_animation_index(anim, 3)
	index4 := under_test.texture_atlas_get_animation_index(anim, 4)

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
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Ping_Pong_Backward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 1)
	index2 := under_test.texture_atlas_get_animation_index(anim, 2)
	index3 := under_test.texture_atlas_get_animation_index(anim, 3)
	index4 := under_test.texture_atlas_get_animation_index(anim, 4)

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
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}, {32, 0, 32, 32}}, origins = {{16, 16}, {16, 16}}, animation_type = .Forward, animation_speed = 2}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 0.5)
	index2 := under_test.texture_atlas_get_animation_index(anim, 1)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_single_frame :: proc(t: ^testing.T) {
	//Given
	anim := under_test.Texture_Atlas_Section_Animated{sources = {{0, 0, 32, 32}}, origins = {{16, 16}}, animation_type = .Forward, animation_speed = 1}

	//When
	index0 := under_test.texture_atlas_get_animation_index(anim, 0)
	index1 := under_test.texture_atlas_get_animation_index(anim, 1)
	index2 := under_test.texture_atlas_get_animation_index(anim, 100)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 0)
	testing.expect_value(t, index2, 0)
}
