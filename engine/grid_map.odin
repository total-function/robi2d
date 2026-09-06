package engine

import "base:runtime"

Grid_Map_Position :: [2]int
Pixel_Position :: [2]int

Grid_Map :: struct($Cell: typeid) {
	grid_width:  int,
	grid_height: int,
	cell_size:   int, // cell_size == cell_width == cell_height
	cell_array:  [dynamic]Cell,
}

grid_map_init :: proc(grid_map: ^Grid_Map($Cell), allocator: runtime.Allocator) {
	size := grid_map.grid_width * grid_map.grid_height
	grid_map.cell_array = make([dynamic]Cell, allocator)
	resize(&grid_map.cell_array, size)
}

grid_map_destroy :: proc(grid_map: Grid_Map($Cell)) {
	delete(grid_map.cell_array)
}

grid_map_add :: proc(
	grid_map: ^Grid_Map($Cell),
	cell: Cell,
	grid_map_position: Grid_Map_Position,
) {
	index := grid_map_calculate_index(grid_map^, grid_map_position)
	grid_map.cell_array[index] = cell
}

grid_map_delete :: proc(grid_map: ^Grid_Map($Cell), grid_map_position: Grid_Map_Position) {
	index := grid_map_calculate_index(grid_map^, grid_map_position)
	grid_map.cell_array[index] = Cell{}
}

grid_map_get :: proc(grid_map: Grid_Map($Cell), grid_map_position: Grid_Map_Position) -> Cell {
	index := grid_map_calculate_index(grid_map, grid_map_position)
	return grid_map.cell_array[index]
}

grid_map_calculate_index :: proc(
	grid_map: Grid_Map($Cell),
	grid_map_position: Grid_Map_Position,
) -> int {
	assert(
		grid_map_position.x >= 0 &&
		grid_map_position.x < grid_map.grid_width &&
		grid_map_position.y >= 0 &&
		grid_map_position.y < grid_map.grid_height,
		"grid_map_calculate_index: position out of bounds for grid",
	)

	return grid_map_position.y * grid_map.grid_width + grid_map_position.x
}

grid_map_pixel_position_to_grid_position :: proc(
	grid_map: Grid_Map($Cell),
	pixel_position: Pixel_Position,
) -> Grid_Map_Position {
	assert(
		grid_map.cell_size > 0,
		"grid_map_pixel_position_to_grid_position: cell_size must be > 0",
	)
	return {
		_floor_div(pixel_position.x, grid_map.cell_size),
		_floor_div(pixel_position.y, grid_map.cell_size),
	}
}

grid_map_grid_position_to_pixel_position :: proc(
	grid_map: Grid_Map($Cell),
	grid_map_position: Grid_Map_Position,
) -> Pixel_Position {
	return grid_map_position * grid_map.cell_size
}
