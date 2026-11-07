#+build !js
package engine

import "core:slice"
import "core:testing"

@(test)
atlas_pack_places_two_entries_in_one_row :: proc(t: ^testing.T) {
	// Given two entries that fit side by side
	entries := []Atlas_Pack_Entry{{16, 16}, {32, 16}}

	// When they are packed into a 64 texel wide atlas
	result, ok := atlas_pack(entries, 64)

	// Then both entries share the first row
	testing.expect(t, ok)
	testing.expect_value(t, len(result.placements), 2)
	testing.expect_value(t, result.placements[0], Atlas_Pack_Placement{0, 0, 16, 16})
	testing.expect_value(t, result.placements[1], Atlas_Pack_Placement{16, 0, 32, 16})
	testing.expect_value(t, result.width, 48)
	testing.expect_value(t, result.height, 16)
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_wraps_to_second_row :: proc(t: ^testing.T) {
	// Given two entries that cannot share one row
	entries := []Atlas_Pack_Entry{{32, 16}, {32, 16}}

	// When they are packed into a 32 texel wide atlas
	result, ok := atlas_pack(entries, 32)

	// Then the second entry starts a new row below the first
	testing.expect(t, ok)
	testing.expect_value(t, len(result.placements), 2)
	testing.expect_value(t, result.placements[0], Atlas_Pack_Placement{0, 0, 32, 16})
	testing.expect_value(t, result.placements[1], Atlas_Pack_Placement{0, 16, 32, 16})
	testing.expect_value(t, result.width, 32)
	testing.expect_value(t, result.height, 32)
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_keeps_placements_apart_with_padding :: proc(t: ^testing.T) {
	// Given mixed entries and a 4 texel gap
	entries := []Atlas_Pack_Entry{{16, 16}, {24, 8}, {8, 8}, {32, 16}, {16, 24}}

	// When they are packed into a 48 texel wide atlas
	result, ok := atlas_pack(entries, 48, 4)

	// Then no two placements overlap
	testing.expect(t, ok)
	for left_index in 0 ..< len(result.placements) {
		for right_index in left_index + 1 ..< len(result.placements) {
			left := result.placements[left_index]
			right := result.placements[right_index]
			overlaps :=
				left.x < right.x + right.width &&
				right.x < left.x + left.width &&
				left.y < right.y + right.height &&
				right.y < left.y + left.height
			testing.expect(t, !overlaps)
		}
	}
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_keeps_placements_inside_extent :: proc(t: ^testing.T) {
	// Given mixed entries and a 4 texel gap
	entries := []Atlas_Pack_Entry{{16, 16}, {24, 8}, {8, 8}, {32, 16}, {16, 24}}

	// When they are packed into a 48 texel wide atlas
	result, ok := atlas_pack(entries, 48, 4)

	// Then every placement sits inside the reported extent
	testing.expect(t, ok)
	for placement in result.placements {
		testing.expect(t, placement.x >= 0)
		testing.expect(t, placement.y >= 0)
		testing.expect(t, placement.x + placement.width <= result.width)
		testing.expect(t, placement.y + placement.height <= result.height)
	}
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_keeps_input_order :: proc(t: ^testing.T) {
	// Given entries in mixed sizes
	entries := []Atlas_Pack_Entry{{8, 8}, {32, 32}, {16, 16}, {24, 12}}

	// When they are packed into a 64 texel wide atlas
	result, ok := atlas_pack(entries, 64, 2)

	// Then placement i has the size of entry i
	testing.expect(t, ok)
	testing.expect_value(t, len(result.placements), len(entries))
	for entry, index in entries {
		testing.expect_value(t, result.placements[index].width, entry.width)
		testing.expect_value(t, result.placements[index].height, entry.height)
	}
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_is_deterministic :: proc(t: ^testing.T) {
	// Given the same entries and options
	entries := []Atlas_Pack_Entry{{16, 16}, {32, 8}, {8, 24}, {24, 24}, {16, 8}}

	// When the packer runs twice
	first, first_ok := atlas_pack(entries, 48, 3)
	second, second_ok := atlas_pack(entries, 48, 3)

	// Then both calls return the same placements
	testing.expect(t, first_ok)
	testing.expect(t, second_ok)
	testing.expect(t, slice.equal(first.placements, second.placements))
	testing.expect_value(t, first.width, second.width)
	testing.expect_value(t, first.height, second.height)
	atlas_pack_destroy(&first)
	atlas_pack_destroy(&second)
}

@(test)
atlas_pack_rejects_entry_wider_than_max_width :: proc(t: ^testing.T) {
	// Given one entry wider than the atlas
	entries := []Atlas_Pack_Entry{{16, 16}, {80, 16}}

	// When they are packed into a 64 texel wide atlas
	result, ok := atlas_pack(entries, 64)

	// Then the pack fails and returns a zero result
	testing.expect(t, !ok)
	testing.expect_value(t, len(result.placements), 0)
	testing.expect_value(t, result.width, 0)
	testing.expect_value(t, result.height, 0)
}

@(test)
atlas_pack_accepts_empty_input :: proc(t: ^testing.T) {
	// Given no entries
	entries := []Atlas_Pack_Entry{}

	// When they are packed
	result, ok := atlas_pack(entries, 64)

	// Then the pack succeeds with no placements and no extent
	testing.expect(t, ok)
	testing.expect_value(t, len(result.placements), 0)
	testing.expect_value(t, result.width, 0)
	testing.expect_value(t, result.height, 0)
	atlas_pack_destroy(&result)
}

@(test)
atlas_pack_destroy_twice_is_safe :: proc(t: ^testing.T) {
	// Given a packed result
	entries := []Atlas_Pack_Entry{{16, 16}, {32, 16}}
	result, ok := atlas_pack(entries, 64)
	testing.expect(t, ok)

	// When destroy runs twice
	atlas_pack_destroy(&result)
	atlas_pack_destroy(&result)

	// Then the result is zero and the second call does nothing
	testing.expect(t, result.placements == nil)
	testing.expect_value(t, result.width, 0)
	testing.expect_value(t, result.height, 0)
}
