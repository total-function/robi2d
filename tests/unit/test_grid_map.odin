package tests_unit

import "core:testing"

import under_test "../../engine"

Test_Cell :: struct {
	tile_type: int,
}

Test_Grid_Map :: under_test.Grid_Map(Test_Cell)

@(test)
test_grid_map_add_get_roundtrip :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)
	position := under_test.Grid_Map_Position{1, 2}

	//When
	under_test.grid_map_add(&grid_map, Test_Cell{tile_type = 42}, position)
	cell := under_test.grid_map_get(grid_map, position)

	//Then
	testing.expect_value(t, cell.tile_type, 42)
}

@(test)
test_grid_map_get_defaults_to_zero_cell :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)

	//When
	cell := under_test.grid_map_get(grid_map, {2, 1})

	//Then
	testing.expect_value(t, cell.tile_type, 0)
}

@(test)
test_grid_map_delete_resets_cell :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)
	position := under_test.Grid_Map_Position{1, 2}
	under_test.grid_map_add(&grid_map, Test_Cell{tile_type = 42}, position)

	//When
	under_test.grid_map_delete(&grid_map, position)
	cell := under_test.grid_map_get(grid_map, position)

	//Then
	testing.expect_value(t, cell.tile_type, 0)
}

@(test)
test_grid_map_distinct_positions_do_not_overwrite :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)

	//When
	under_test.grid_map_add(&grid_map, Test_Cell{tile_type = 1}, {0, 0})
	under_test.grid_map_add(&grid_map, Test_Cell{tile_type = 2}, {2, 2})

	//Then
	testing.expect_value(t, under_test.grid_map_get(grid_map, {0, 0}).tile_type, 1)
	testing.expect_value(t, under_test.grid_map_get(grid_map, {2, 2}).tile_type, 2)
}

@(test)
test_grid_map_calculate_index_linearizes_row_major :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)

	//When
	index := under_test.grid_map_calculate_index(grid_map, {1, 2})

	//Then
	testing.expect_value(t, index, 2 * 3 + 1)
}

@(test)
test_grid_map_pixel_position_roundtrip :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)

	//When
	grid_position := under_test.grid_map_pixel_position_to_grid_position(grid_map, {33, 49})
	pixel_position := under_test.grid_map_grid_position_to_pixel_position(grid_map, {2, 3})

	//Then
	testing.expect_value(t, grid_position.x, 2)
	testing.expect_value(t, grid_position.y, 3)
	testing.expect_value(t, pixel_position.x, 32)
	testing.expect_value(t, pixel_position.y, 48)
}

@(test)
test_grid_map_pixel_position_negative_floors :: proc(t: ^testing.T) {
	//Given
	grid_map: Test_Grid_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)

	//When
	grid_position := under_test.grid_map_pixel_position_to_grid_position(grid_map, {-1, -1})

	//Then — must floor, not truncate toward zero
	testing.expect_value(t, grid_position.x, -1)
	testing.expect_value(t, grid_position.y, -1)
}