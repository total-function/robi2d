package tests_engine

import "core:testing"

import under_test "../../sources/engine"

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
