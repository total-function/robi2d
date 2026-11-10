package assetlib

import "core:slice"
import "core:testing"

@(test)
atlas_build_pack_empty_input_is_one_by_one :: proc(t: ^testing.T) {
	// Given no entries
	entries: []Atlas_Entry

	// When they are packed
	result, err := atlas_build_pack(entries, 64, 64, 2)
	if !testing.expect_value(t, err, Atlas_Error.None) {
		return
	}
	defer delete(result.placements)

	// Then the atlas is the smallest allowed size and holds nothing
	testing.expect_value(t, len(result.placements), 0)
	testing.expect_value(t, result.width, 1)
	testing.expect_value(t, result.height, 1)
}

@(test)
atlas_build_pack_single_entry_pads_the_border :: proc(t: ^testing.T) {
	// Given one 16x8 entry and a padding of 2
	entries := []Atlas_Entry{{name = "badge", width = 16, height = 8}}

	// When it is packed
	result, err := atlas_build_pack(entries, 64, 64, 2)
	if !testing.expect_value(t, err, Atlas_Error.None) {
		return
	}
	defer delete(result.placements)

	// Then the entry is inset by the padding on every side
	testing.expect_value(t, len(result.placements), 1)
	testing.expect_value(t, result.placements[0].x, 2)
	testing.expect_value(t, result.placements[0].y, 2)
	testing.expect_value(t, result.placements[0].width, 16)
	testing.expect_value(t, result.placements[0].height, 8)
	testing.expect_value(t, result.width, 20)
	testing.expect_value(t, result.height, 12)
}

@(test)
atlas_build_pack_sorts_by_height_then_name_and_fills_a_shelf :: proc(t: ^testing.T) {
	// Given entries of different heights in a scrambled order
	entries := []Atlas_Entry {
		{name = "a", width = 8, height = 8},
		{name = "b", width = 16, height = 16},
		{name = "c", width = 8, height = 4},
		{name = "d", width = 16, height = 8},
	}

	// When they are packed on one shelf
	result, err := atlas_build_pack(entries, 64, 64, 1)
	if !testing.expect_value(t, err, Atlas_Error.None) {
		return
	}
	defer delete(result.placements)

	// Then the order is height descending, then name
	testing.expect_value(t, len(result.placements), 4)
	testing.expect_value(t, result.placements[0].name, "b")
	testing.expect_value(t, result.placements[1].name, "a")
	testing.expect_value(t, result.placements[2].name, "d")
	testing.expect_value(t, result.placements[3].name, "c")

	// And each entry follows the previous one with one padding gap
	testing.expect_value(t, result.placements[0].x, 1)
	testing.expect_value(t, result.placements[1].x, 18)
	testing.expect_value(t, result.placements[2].x, 27)
	testing.expect_value(t, result.placements[3].x, 44)
	testing.expect_value(t, result.width, 53)
	testing.expect_value(t, result.height, 18)
}

@(test)
atlas_build_pack_wraps_to_a_new_shelf :: proc(t: ^testing.T) {
	// Given three entries that do not share one shelf
	entries := []Atlas_Entry {
		{name = "a", width = 8, height = 8},
		{name = "b", width = 8, height = 8},
		{name = "c", width = 8, height = 8},
	}

	// When they are packed into a narrow atlas
	result, err := atlas_build_pack(entries, 20, 64, 1)
	if !testing.expect_value(t, err, Atlas_Error.None) {
		return
	}
	defer delete(result.placements)

	// Then the third entry starts a new shelf below the first
	testing.expect_value(t, result.placements[0].x, 1)
	testing.expect_value(t, result.placements[0].y, 1)
	testing.expect_value(t, result.placements[1].x, 10)
	testing.expect_value(t, result.placements[1].y, 1)
	testing.expect_value(t, result.placements[2].x, 1)
	testing.expect_value(t, result.placements[2].y, 10)
	testing.expect_value(t, result.width, 19)
	testing.expect_value(t, result.height, 19)
}

@(test)
atlas_build_pack_rejects_invalid_input :: proc(t: ^testing.T) {
	// Given a positive entry
	entries := []Atlas_Entry{{name = "a", width = 8, height = 8}}

	// When one argument is invalid
	zero_size := []Atlas_Entry{{name = "a", width = 0, height = 8}}

	// Then each invalid case reports its own error
	_, zero_err := atlas_build_pack(zero_size, 64, 64, 1)
	testing.expect_value(t, zero_err, Atlas_Error.Invalid_Entry)

	_, padding_err := atlas_build_pack(entries, 64, 64, -1)
	testing.expect_value(t, padding_err, Atlas_Error.Invalid_Padding)

	_, max_err := atlas_build_pack(entries, 0, 64, 1)
	testing.expect_value(t, max_err, Atlas_Error.Invalid_Max_Size)

	too_wide := []Atlas_Entry{{name = "a", width = 20, height = 20}}
	_, large_err := atlas_build_pack(too_wide, 10, 10, 1)
	testing.expect_value(t, large_err, Atlas_Error.Entry_Too_Large)

	duplicate := []Atlas_Entry {
		{name = "a", width = 4, height = 4},
		{name = "a", width = 4, height = 4},
	}
	_, duplicate_err := atlas_build_pack(duplicate, 64, 64, 1)
	testing.expect_value(t, duplicate_err, Atlas_Error.Duplicate_Name)
}

@(test)
atlas_build_pack_reports_overflow :: proc(t: ^testing.T) {
	// Given six 8x8 entries that need three shelves
	entries := []Atlas_Entry {
		{name = "a", width = 8, height = 8},
		{name = "b", width = 8, height = 8},
		{name = "c", width = 8, height = 8},
		{name = "d", width = 8, height = 8},
		{name = "e", width = 8, height = 8},
		{name = "f", width = 8, height = 8},
	}

	// When the atlas is too short for the third shelf
	result, err := atlas_build_pack(entries, 20, 20, 1)
	defer delete(result.placements)

	// Then packing is rejected
	testing.expect_value(t, err, Atlas_Error.Overflow)
}

@(test)
atlas_build_pack_is_deterministic :: proc(t: ^testing.T) {
	// Given a mixed set of entries
	entries := []Atlas_Entry {
		{name = "tall", width = 6, height = 12},
		{name = "wide", width = 12, height = 6},
		{name = "small", width = 4, height = 4},
		{name = "another", width = 4, height = 4},
	}

	// When the same input is packed twice
	first, first_err := atlas_build_pack(entries, 40, 40, 2)
	if !testing.expect_value(t, first_err, Atlas_Error.None) {
		return
	}
	defer delete(first.placements)
	second, second_err := atlas_build_pack(entries, 40, 40, 2)
	if !testing.expect_value(t, second_err, Atlas_Error.None) {
		return
	}
	defer delete(second.placements)

	// Then both results are identical
	testing.expect_value(t, first.width, second.width)
	testing.expect_value(t, first.height, second.height)
	testing.expect_value(t, len(first.placements), len(second.placements))
	testing.expect(t, slice.equal(first.placements, second.placements), "placements differ")
}

@(test)
atlas_build_compose_copies_pixels_and_leaves_gaps_transparent :: proc(t: ^testing.T) {
	// Given two 2x2 images with different colors
	green := RGBA_Pixel{0, 255, 0, 255}
	red := RGBA_Pixel{255, 0, 0, 255}
	green_image, green_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, green_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&green_image)
	preview_fill(&green_image, green)
	red_image, red_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, red_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&red_image)
	preview_fill(&red_image, red)

	entries := []Atlas_Entry {
		{name = "red", width = 2, height = 2},
		{name = "green", width = 2, height = 2},
	}
	packed, pack_err := atlas_build_pack(entries, 16, 16, 1)
	if !testing.expect_value(t, pack_err, Atlas_Error.None) {
		return
	}
	defer delete(packed.placements)

	// When they are composed
	atlas, compose_err := atlas_build_compose(
		[]RGBA_Image{red_image, green_image},
		[]string{"red", "green"},
		packed,
	)
	if !testing.expect_value(t, compose_err, Atlas_Error.None) {
		return
	}
	defer png_write_image_destroy(&atlas)

	// Then each image lands at its placement
	green_placement, green_found := _atlas_test_placement(&packed, "green")
	if !testing.expect(t, green_found, "the green placement is missing") {
		return
	}
	red_placement, red_found := _atlas_test_placement(&packed, "red")
	if !testing.expect(t, red_found, "the red placement is missing") {
		return
	}
	green_pixel, _ := png_write_image_get(&atlas, green_placement.x, green_placement.y)
	red_pixel, _ := png_write_image_get(&atlas, red_placement.x, red_placement.y)
	testing.expect_value(t, green_pixel, green)
	testing.expect_value(t, red_pixel, red)

	// And the border and inter-entry gaps stay transparent
	corner, _ := png_write_image_get(&atlas, 0, 0)
	gap, _ := png_write_image_get(&atlas, green_placement.x + 2, green_placement.y)
	testing.expect_value(t, corner, RGBA_Pixel{0, 0, 0, 0})
	testing.expect_value(t, gap, RGBA_Pixel{0, 0, 0, 0})
}

@(test)
atlas_build_compose_rejects_name_and_size_mismatches :: proc(t: ^testing.T) {
	// Given one packed 2x2 entry
	entries := []Atlas_Entry{{name = "a", width = 2, height = 2}}
	packed, pack_err := atlas_build_pack(entries, 16, 16, 1)
	if !testing.expect_value(t, pack_err, Atlas_Error.None) {
		return
	}
	defer delete(packed.placements)

	image, image_err := png_write_image_create(2, 2)
	if !testing.expect_value(t, image_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&image)

	// When the name does not match
	_, name_err := atlas_build_compose([]RGBA_Image{image}, []string{"b"}, packed)
	testing.expect_value(t, name_err, Atlas_Error.Name_Mismatch)

	// And when the size does not match
	large, large_err := png_write_image_create(4, 4)
	if !testing.expect_value(t, large_err, Png_Write_Error.None) {
		return
	}
	defer png_write_image_destroy(&large)
	_, size_err := atlas_build_compose([]RGBA_Image{large}, []string{"a"}, packed)
	testing.expect_value(t, size_err, Atlas_Error.Size_Mismatch)

	// And when the count does not match
	_, count_err := atlas_build_compose([]RGBA_Image{image}, []string{"a", "b"}, packed)
	testing.expect_value(t, count_err, Atlas_Error.Count_Mismatch)
}

@(private)
_atlas_test_placement :: proc(
	result: ^Atlas_Pack_Result,
	name: string,
) -> (
	placement: Atlas_Placement,
	found: bool,
) {
	for entry in result.placements {
		if entry.name == name {
			return entry, true
		}
	}
	return {}, false
}
