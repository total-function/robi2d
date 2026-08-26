package tests_engine

import "core:mem"
import "core:testing"

import under_test "../../engine"

DESCRIPTOR_VALID :: `
{
	"tile_size": [16, 16],
	"tiles": {
		"tree_pine": {"column": 0, "row": 1, "origin": [8, 8]}
	},
	"animations": {
		"water": {"frames": [[0, 7], [1, 7]], "fps": 6, "mode": "ping_pong_forward"}
	}
}
`

DESCRIPTOR_INVALID :: `{"tile_size": [16,`

@(test)
test_texture_atlas_parse_descriptor_when_valid :: proc(t: ^testing.T) {
	//Given
	//When
	descriptor, ok := under_test.texture_atlas_parse_descriptor(
		transmute([]u8)string(DESCRIPTOR_VALID),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, ok)
	testing.expect_value(t, descriptor.tile_size, [2]int{16, 16})
	testing.expect_value(t, len(descriptor.tiles), 1)
	tree_pine, found := descriptor.tiles["tree_pine"]
	testing.expect(t, found)
	testing.expect_value(t, tree_pine.column, 0)
	testing.expect_value(t, tree_pine.row, 1)
	testing.expect_value(t, tree_pine.origin, under_test.Vec2{8, 8})

	testing.expect_value(t, len(descriptor.animations), 1)
	water, water_found := descriptor.animations["water"]
	testing.expect(t, water_found)
	testing.expect_value(t, len(water.frames), 2)
	testing.expect_value(t, water.frames[0], [2]int{0, 7})
	testing.expect_value(t, water.frames[1], [2]int{1, 7})
	testing.expect_value(t, water.fps, 6)
	testing.expect_value(t, water.mode, "ping_pong_forward")

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_parse_descriptor_when_invalid :: proc(t: ^testing.T) {
	//Given
	//When
	_, ok := under_test.texture_atlas_parse_descriptor(
		transmute([]u8)string(DESCRIPTOR_INVALID),
		context.temp_allocator,
	)

	//Then
	testing.expect(t, !ok)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_grid_tile :: proc(t: ^testing.T) {
	//Given
	tiles := make(map[string]under_test.Texture_Atlas_Tile_Descriptor, 1, context.temp_allocator)
	tiles["tree_pine"] = under_test.Texture_Atlas_Tile_Descriptor {
		column = 0,
		row    = 1,
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size = {16, 16},
		tiles     = tiles,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	testing.expect_value(t, len(sections), 1)
	section, found := sections["tree_pine"]
	testing.expect(t, found)
	static_section := section.(under_test.Texture_Atlas_Section_Static)
	testing.expect_value(t, static_section.source, under_test.Rect{0, 16, 16, 16})
	testing.expect_value(t, static_section.origin, under_test.Vec2{0, 0})

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_multi_tile :: proc(t: ^testing.T) {
	//Given
	tiles := make(map[string]under_test.Texture_Atlas_Tile_Descriptor, 1, context.temp_allocator)
	tiles["chest_big"] = under_test.Texture_Atlas_Tile_Descriptor {
		column = 2,
		row    = 3,
		width  = 2,
		height = 2,
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size = {16, 16},
		tiles     = tiles,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	section := sections["chest_big"].(under_test.Texture_Atlas_Section_Static)
	testing.expect_value(t, section.source, under_test.Rect{32, 48, 32, 32})

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_pixel_rect :: proc(t: ^testing.T) {
	//Given
	tiles := make(map[string]under_test.Texture_Atlas_Tile_Descriptor, 1, context.temp_allocator)
	tiles["banner_it"] = under_test.Texture_Atlas_Tile_Descriptor {
		rect   = {320, 0, 48, 96},
		origin = {24, 0},
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size = {16, 16},
		tiles     = tiles,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	section := sections["banner_it"].(under_test.Texture_Atlas_Section_Static)
	testing.expect_value(t, section.source, under_test.Rect{320, 0, 48, 96})
	testing.expect_value(t, section.origin, under_test.Vec2{24, 0})

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_animation_frame_list :: proc(t: ^testing.T) {
	//Given
	animations := make(
		map[string]under_test.Texture_Atlas_Animation_Descriptor,
		1,
		context.temp_allocator,
	)
	animations["water"] = under_test.Texture_Atlas_Animation_Descriptor {
		frames = {{0, 7}, {1, 7}, {2, 7}},
		fps    = 6,
		mode   = "ping_pong_forward",
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size  = {16, 16},
		animations = animations,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	section := sections["water"].(under_test.Texture_Atlas_Section_Animated)
	testing.expect_value(t, len(section.sources), 3)
	testing.expect_value(t, section.sources[0], under_test.Rect{0, 112, 16, 16})
	testing.expect_value(t, section.sources[1], under_test.Rect{16, 112, 16, 16})
	testing.expect_value(t, section.sources[2], under_test.Rect{32, 112, 16, 16})
	testing.expect_value(
		t,
		section.animation_type,
		under_test.Texture_Atlas_Animation_Type.Ping_Pong_Forward,
	)
	testing.expect_value(t, section.animation_speed, 6)

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_animation_row_range :: proc(t: ^testing.T) {
	//Given
	animations := make(
		map[string]under_test.Texture_Atlas_Animation_Descriptor,
		1,
		context.temp_allocator,
	)
	animations["torch"] = under_test.Texture_Atlas_Animation_Descriptor {
		row          = 9,
		start_column = 2,
		end_column   = 4,
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size  = {16, 16},
		animations = animations,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	section := sections["torch"].(under_test.Texture_Atlas_Section_Animated)
	testing.expect_value(t, len(section.sources), 3)
	testing.expect_value(t, section.sources[0], under_test.Rect{32, 144, 16, 16})
	testing.expect_value(t, section.sources[1], under_test.Rect{48, 144, 16, 16})
	testing.expect_value(t, section.sources[2], under_test.Rect{64, 144, 16, 16})
	testing.expect_value(
		t,
		section.animation_type,
		under_test.Texture_Atlas_Animation_Type.Forward,
	)
	testing.expect_value(
		t,
		section.animation_speed,
		under_test.TEXTURE_ATLAS_DEFAULT_ANIMATION_SPEED,
	)

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_build_sections_when_animation_unknown_mode :: proc(t: ^testing.T) {
	//Given
	animations := make(
		map[string]under_test.Texture_Atlas_Animation_Descriptor,
		1,
		context.temp_allocator,
	)
	animations["broken"] = under_test.Texture_Atlas_Animation_Descriptor {
		frames = {{0, 0}},
		mode   = "sideways",
	}
	descriptor := under_test.Texture_Atlas_Descriptor {
		tile_size  = {16, 16},
		animations = animations,
	}

	//When
	sections := under_test._texture_atlas_build_sections(&descriptor, context.temp_allocator)

	//Then
	testing.expect_value(t, len(sections), 0)

	under_test._texture_atlas_sections_destroy(&sections, context.temp_allocator)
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
test_texture_atlas_get_when_section_found :: proc(t: ^testing.T) {
	//Given
	sections := make(map[string]under_test.Texture_Atlas_Section, 1, context.temp_allocator)
	sections["tree_pine"] = under_test.Texture_Atlas_Section_Static {
			source = {0, 16, 16, 16},
		}
	texture_atlas := under_test.Texture_Atlas {
			sections = sections,
		}

	//When
	section, found := under_test.texture_atlas_get(texture_atlas, "tree_pine")

	//Then
	testing.expect(t, found)
	static_section := section.(under_test.Texture_Atlas_Section_Static)
	testing.expect_value(t, static_section.source, under_test.Rect{0, 16, 16, 16})

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_when_section_missing :: proc(t: ^testing.T) {
	//Given
	sections := make(map[string]under_test.Texture_Atlas_Section, 1, context.temp_allocator)
	sections["tree_pine"] = under_test.Texture_Atlas_Section_Static {
			source = {0, 16, 16, 16},
		}
	texture_atlas := under_test.Texture_Atlas {
			sections = sections,
		}

	//When
	_, found := under_test.texture_atlas_get(texture_atlas, "dragon")

	//Then
	testing.expect(t, !found)

	mem.free_all(context.temp_allocator)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_forward :: proc(t: ^testing.T) {
	//Given
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}},
			origins         = {{16, 16}, {16, 16}, {16, 16}},
			animation_type  = .Forward,
			animation_speed = 1,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 2)
	index3 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 3)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 2)
	testing.expect_value(t, index3, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_backward :: proc(t: ^testing.T) {
	//Given
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}, {64, 0, 32, 32}},
			origins         = {{16, 16}, {16, 16}, {16, 16}},
			animation_type  = .Backward,
			animation_speed = 1,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 2)
	index3 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 3)

	//When
	testing.expect_value(t, index0, 2)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
	testing.expect_value(t, index3, 2)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_ping_pong_forward :: proc(t: ^testing.T) {
	//Given
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
			origins         = {{16, 16}, {16, 16}},
			animation_type  = .Ping_Pong_Forward,
			animation_speed = 1,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 2)
	index3 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 3)
	index4 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 4)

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
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
			origins         = {{16, 16}, {16, 16}},
			animation_type  = .Ping_Pong_Backward,
			animation_speed = 1,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 2)
	index3 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 3)
	index4 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 4)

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
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}, {32, 0, 32, 32}},
			origins         = {{16, 16}, {16, 16}},
			animation_type  = .Forward,
			animation_speed = 2,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0.5)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 1)
	testing.expect_value(t, index2, 0)
}

@(test)
test_texture_atlas_get_animation_index_when_animation_single_frame :: proc(t: ^testing.T) {
	//Given
	texture_atlas_section_animated := under_test.Texture_Atlas_Section_Animated {
			sources         = {{0, 0, 32, 32}},
			origins         = {{16, 16}},
			animation_type  = .Forward,
			animation_speed = 1,
		}

	//When
	index0 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 0)
	index1 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 1)
	index2 := under_test.texture_atlas_get_animation_index(texture_atlas_section_animated, 100)

	//Then
	testing.expect_value(t, index0, 0)
	testing.expect_value(t, index1, 0)
	testing.expect_value(t, index2, 0)
}
