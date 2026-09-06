package tests_unit

import "core:math/linalg"
import "core:testing"

import under_test "../../engine"

Dual_Grid_Tile_Type :: enum {
	Grass,
	Path,
}

Dual_Grid_Test_Map :: under_test.Grid_Map(Dual_Grid_Tile_Type)
Dual_Grid_Test_World_Map :: under_test.World_Map(Dual_Grid_Tile_Type)

@(test)
test_dual_grid_tileset_make_copies_default_table :: proc(t: ^testing.T) {
	//Given
	tileset := under_test.dual_grid_tileset_make({}, 16)

	//Then
	testing.expect_value(t, tileset.tile_size, 16)
	testing.expect_value(t, tileset.mask_to_txty[0], [2]int{0, 3})
	testing.expect_value(t, tileset.mask_to_txty[15], [2]int{2, 1})
	testing.expect_value(t, len(tileset.mask_to_txty), 16)
}

@(test)
test_dual_grid_tileset_make_accepts_custom_table :: proc(t: ^testing.T) {
	//Given — art with a different tile arrangement than the standard layout
	custom_table: [16][2]int
	custom_table[15] = {7, 7}

	//When
	tileset := under_test.dual_grid_tileset_make({}, 16, custom_table)

	//Then
	testing.expect_value(t, tileset.mask_to_txty[15], [2]int{7, 7})
	testing.expect_value(t, tileset.mask_to_txty[0], [2]int{0, 0})
}

@(test)
test_dual_grid_visible_tile_range_centered_camera :: proc(t: ^testing.T) {
	//Given
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	screen_size := under_test.Vec2{1280, 720}

	//When
	tile_min, tile_max := under_test.camera_visible_tile_range(camera, screen_size, 16)

	//Then
	testing.expect_value(t, tile_min.x, -40) // floor(-640/16)
	testing.expect_value(t, tile_min.y, -23) // floor(-360/16)
	testing.expect_value(t, tile_max.x, 40)
	testing.expect_value(t, tile_max.y, 22)
}

@(test)
test_dual_grid_visible_tile_range_rotated_90_swaps_extents :: proc(t: ^testing.T) {
	//Given — 90-degree rotation turns the 1280x720 view on its side
	camera := under_test.DEFAULT_CAMERA
	camera.target = {0, 0}
	camera.zoom = 1
	camera.visibility_padding = 0
	camera.rotation = linalg.PI / 2
	screen_size := under_test.Vec2{1280, 720}

	//When
	tile_min, tile_max := under_test.camera_visible_tile_range(camera, screen_size, 16)

	//Then — half extents swap: 360 wide, 640 tall
	testing.expect_value(t, tile_min.x, -23)
	testing.expect_value(t, tile_min.y, -40)
	testing.expect_value(t, tile_max.x, 22)
	testing.expect_value(t, tile_max.y, 40)
}

@(test)
test_dual_grid_visible_tile_range_rotated_45_covers_unrotated :: proc(t: ^testing.T) {
	//Given
	screen_size := under_test.Vec2{1280, 720}
	plain := under_test.DEFAULT_CAMERA
	plain.target = {0, 0}
	plain.zoom = 1
	plain.visibility_padding = 0
	rotated := plain
	rotated.rotation = linalg.PI / 4

	//When
	plain_min, plain_max := under_test.camera_visible_tile_range(plain, screen_size, 16)
	rot_min, rot_max := under_test.camera_visible_tile_range(rotated, screen_size, 16)

	//Then — rotated AABB must be a superset of the unrotated one
	testing.expect(t, rot_min.x <= plain_min.x, "rotated min.x must cover plain")
	testing.expect(t, rot_min.y <= plain_min.y, "rotated min.y must cover plain")
	testing.expect(t, rot_max.x >= plain_max.x, "rotated max.x must cover plain")
	testing.expect(t, rot_max.y >= plain_max.y, "rotated max.y must cover plain")
	testing.expect(
		t,
		rot_min.x < plain_min.x && rot_max.x > plain_max.x,
		"45-degree rotation must strictly expand the range",
	)
}

@(test)
test_dual_grid_compute_mask_all_corners_active :: proc(t: ^testing.T) {
	//Given
	grid_map: Dual_Grid_Test_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {0, 0})
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {1, 0})
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {1, 1})
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {0, 1})

	//When
	mask := under_test._dual_grid_compute_mask(&grid_map, {1, 1}, Dual_Grid_Tile_Type.Path)

	//Then
	testing.expect_value(t, mask, 1 | 2 | 4 | 8)
}

@(test)
test_dual_grid_compute_mask_tl_only :: proc(t: ^testing.T) {
	//Given
	grid_map: Dual_Grid_Test_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {1, 1})

	//When — cell (2,2) corners are TL(1,1), TR(2,1), BR(2,2), BL(1,2)
	mask := under_test._dual_grid_compute_mask(&grid_map, {2, 2}, Dual_Grid_Tile_Type.Path)

	//Then
	testing.expect_value(t, mask, 1)
}

@(test)
test_dual_grid_compute_mask_out_of_bounds_are_inactive :: proc(t: ^testing.T) {
	//Given
	grid_map: Dual_Grid_Test_Map
	grid_map.grid_width = 3
	grid_map.grid_height = 3
	grid_map.cell_size = 16
	under_test.grid_map_init(&grid_map, context.allocator)
	defer under_test.grid_map_destroy(grid_map)
	under_test.grid_map_add(&grid_map, Dual_Grid_Tile_Type.Path, {0, 0})

	//When — cell (0,0) corners: TL(-1,-1), TR(0,-1), BR(0,0), BL(-1,0); only BR in bounds
	mask := under_test._dual_grid_compute_mask(&grid_map, {0, 0}, Dual_Grid_Tile_Type.Path)

	//Then
	testing.expect_value(t, mask, 4)
}

@(test)
test_world_map_dual_grid_compute_mask :: proc(t: ^testing.T) {
	//Given
	world_map: Dual_Grid_Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set_tile(&world_map, {0, 0}, Dual_Grid_Tile_Type.Path)
	under_test.world_map_set_tile(&world_map, {1, 0}, Dual_Grid_Tile_Type.Path)
	under_test.world_map_set_tile(&world_map, {1, 1}, Dual_Grid_Tile_Type.Path)
	under_test.world_map_set_tile(&world_map, {0, 1}, Dual_Grid_Tile_Type.Path)

	//When
	mask := under_test._world_map_dual_grid_compute_mask(&world_map, {1, 1}, Dual_Grid_Tile_Type.Path)

	//Then
	testing.expect_value(t, mask, 15)
}

@(test)
test_world_map_dual_grid_compute_mask_unloaded_chunk_inactive :: proc(t: ^testing.T) {
	//Given
	world_map: Dual_Grid_Test_World_Map
	under_test.world_map_init(&world_map, 16, 4, 4, nil)
	defer under_test.world_map_destroy(&world_map)

	//When — no chunks loaded, so every corner is inactive
	mask := under_test._world_map_dual_grid_compute_mask(&world_map, {5, 5}, Dual_Grid_Tile_Type.Path)

	//Then
	testing.expect_value(t, mask, 0)
}