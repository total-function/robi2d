package engine

// Maps a 4-bit neighbor mask to a {tx, ty} coordinate within the 4x4 tileset.
// The bits mean:
// Bit 1 (mask 1): Top-left neighbor is the active type
// Bit 2 (mask 2): Top-right neighbor is the active type
// Bit 4 (mask 4): Bottom-right neighbor is the active type
// Bit 8 (mask 8): Bottom-left neighbor is the active type
DUAL_GRID_DEFAULT_MASK_TO_TXTY :: [16][2]int {
	{0, 3}, // 0000
	{3, 3}, // 0001
	{0, 2}, // 0010
	{1, 2}, // 0011
	{1, 3}, // 0100
	{0, 1}, // 0101
	{1, 0}, // 0110
	{2, 2}, // 0111
	{0, 0}, // 1000
	{3, 2}, // 1001
	{2, 3}, // 1010
	{3, 1}, // 1011
	{3, 0}, // 1100
	{2, 0}, // 1101
	{1, 1}, // 1110
	{2, 1}, // 1111
}

@(private)
_dual_grid_draw_cell :: proc(
	texture: Texture,
	tile_size: int,
	position: Tile_Position,
	mask: int,
	mask_to_txty: [16][2]int,
) {
	tile_pixels := f32(tile_size)
	cell_position := Vec2 {
		f32(position.x) * tile_pixels - tile_pixels / 2,
		f32(position.y) * tile_pixels - tile_pixels / 2,
	}
	cell_dimensions := Vec2{tile_pixels, tile_pixels}

	tileset_coords := mask_to_txty[mask]
	source := rect_create(
		Vec2{f32(tileset_coords[0]) * tile_pixels, f32(tileset_coords[1]) * tile_pixels},
		cell_dimensions,
	)
	texture_draw_rect(texture, source, cell_position)
}
