#+build !js
package engine

import "core:testing"

// Expected coordinate for every mask value. The bits are TL = 1, TR = 2,
// BR = 4, BL = 8, in the order documented in `dual_grid.odin` and the karl2d
// dual grid example.
@(private)
_dual_grid_expected_mask_coords := [16][3]int {
	{0b0000, 0, 3},
	{0b0001, 3, 3},
	{0b0010, 0, 2},
	{0b0011, 1, 2},
	{0b0100, 1, 3},
	{0b0101, 0, 1},
	{0b0110, 1, 0},
	{0b0111, 2, 2},
	{0b1000, 0, 0},
	{0b1001, 3, 2},
	{0b1010, 2, 3},
	{0b1011, 3, 1},
	{0b1100, 3, 0},
	{0b1101, 2, 0},
	{0b1110, 1, 1},
	{0b1111, 2, 1},
}

@(test)
dual_grid_default_mask_maps_every_mask_value :: proc(t: ^testing.T) {
	// Given every 4-corner mask and its documented tileset coordinate
	table := DUAL_GRID_DEFAULT_MASK_TO_TXTY

	// When
	for entry in _dual_grid_expected_mask_coords {
		mask := entry[0]
		coords := table[mask]

		// Then the table returns the same 4x4 cell
		testing.expectf(
			t,
			coords == {entry[1], entry[2]},
			"mask %b (TL=%v, TR=%v, BR=%v, BL=%v): expected {%d, %d}, got {%d, %d}",
			mask,
			mask & 1 != 0,
			mask & 2 != 0,
			mask & 4 != 0,
			mask & 8 != 0,
			entry[1],
			entry[2],
			coords[0],
			coords[1],
		)
	}
}

@(test)
dual_grid_default_mask_is_a_bijection_over_the_4x4_tileset :: proc(t: ^testing.T) {
	// Given a set that records every cell the table returns
	table := DUAL_GRID_DEFAULT_MASK_TO_TXTY
	seen: [4][4]bool

	// When every mask is mapped
	for mask in 0 ..< len(table) {
		tile_x, tile_y := table[mask][0], table[mask][1]

		// Then every coordinate is inside the 4x4 grid
		testing.expectf(
			t,
			tile_x >= 0 && tile_x < 4 && tile_y >= 0 && tile_y < 4,
			"mask %b mapped outside the tileset: {%d, %d}",
			mask,
			tile_x,
			tile_y,
		)
		if tile_x < 0 || tile_x >= 4 || tile_y < 0 || tile_y >= 4 {
			continue
		}

		// And no two masks select the same cell
		testing.expectf(
			t,
			!seen[tile_y][tile_x],
			"mask %b reuses cell {%d, %d}",
			mask,
			tile_x,
			tile_y,
		)
		seen[tile_y][tile_x] = true
	}

	// And all 16 cells were used
	for row in seen {
		for cell in row {
			testing.expect(t, cell, "expected every tileset cell to be used")
		}
	}
}

@(test)
dual_grid_mask_bits_follow_the_tl_tr_br_bl_order :: proc(t: ^testing.T) {
	// Given the single-corner masks in the documented bit order
	table := DUAL_GRID_DEFAULT_MASK_TO_TXTY

	// When the table maps them
	top_left := table[0b0001]
	top_right := table[0b0010]
	bottom_right := table[0b0100]
	bottom_left := table[0b1000]

	// Then bit 1 is the top-left corner
	testing.expect_value(t, top_left, [2]int{3, 3})
	// And bit 2 is the top-right corner
	testing.expect_value(t, top_right, [2]int{0, 2})
	// And bit 4 is the bottom-right corner
	testing.expect_value(t, bottom_right, [2]int{1, 3})
	// And bit 8 is the bottom-left corner
	testing.expect_value(t, bottom_left, [2]int{0, 0})

	// And all four bits together select the full cell
	testing.expect_value(t, table[0b1111], [2]int{2, 1})
	// And no corner bits select the empty cell
	testing.expect_value(t, table[0b0000], [2]int{0, 3})
}
