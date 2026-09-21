package tests_unit

import "core:testing"

import under_test "../../engine"

Render_Tile :: enum {
	Grass,
	Path,
}

Render_World_Map :: under_test.World_Map(Render_Tile)

render_world_map_make :: proc(layer_count: int = 1) -> Render_World_Map {
	world_map: Render_World_Map
	under_test.world_map_init(
		&world_map,
		under_test.World_Map_Config(Render_Tile) {
			tile_size = 16,
			chunk_width = 4,
			chunk_height = 4,
			layer_count = layer_count,
		},
	)
	return world_map
}

@(test)
test_world_map_dual_grid_compute_mask :: proc(t: ^testing.T) {
	//Given
	world_map := render_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set(&world_map, {0, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {1, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {1, 1}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {0, 1}, Render_Tile.Path)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When
	mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{1, 1},
		0,
		Render_Tile.Path,
		&cache,
	)

	//Then
	testing.expect_value(t, mask, 15)
}

@(test)
test_world_map_dual_grid_compute_mask_single_corner :: proc(t: ^testing.T) {
	//Given
	world_map := render_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set(&world_map, {1, 1}, Render_Tile.Path)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When — cell (2,2) corners are TL(1,1), TR(2,1), BR(2,2), BL(1,2)
	mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{2, 2},
		0,
		Render_Tile.Path,
		&cache,
	)

	//Then
	testing.expect_value(t, mask, 1)
}

@(test)
test_world_map_dual_grid_compute_mask_across_chunk_boundary :: proc(t: ^testing.T) {
	//Given — chunk width 4, so these tiles live in chunks {0,0} and {1,0}
	world_map := render_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set(&world_map, {3, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {4, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {4, 1}, Render_Tile.Path)
	under_test.world_map_set(&world_map, {3, 1}, Render_Tile.Path)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When
	mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{4, 1},
		0,
		Render_Tile.Path,
		&cache,
	)

	//Then
	testing.expect_value(t, mask, 15)
}

@(test)
test_world_map_dual_grid_cache_is_map_scoped :: proc(t: ^testing.T) {
	//Given — two maps sharing one cache
	world_map_with_path := render_world_map_make()
	defer under_test.world_map_destroy(&world_map_with_path)
	world_map_empty := render_world_map_make()
	defer under_test.world_map_destroy(&world_map_empty)
	under_test.world_map_set(&world_map_with_path, {0, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map_with_path, {1, 0}, Render_Tile.Path)
	under_test.world_map_set(&world_map_with_path, {1, 1}, Render_Tile.Path)
	under_test.world_map_set(&world_map_with_path, {0, 1}, Render_Tile.Path)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When
	path_mask := under_test._world_map_dual_grid_compute_mask(
		&world_map_with_path,
		{1, 1},
		0,
		Render_Tile.Path,
		&cache,
	)
	empty_mask := under_test._world_map_dual_grid_compute_mask(
		&world_map_empty,
		{1, 1},
		0,
		Render_Tile.Path,
		&cache,
	)

	//Then — the second map must not read the first map's cached chunks
	testing.expect_value(t, path_mask, 15)
	testing.expect_value(t, empty_mask, 0)
}

@(test)
test_world_map_dual_grid_compute_mask_is_layer_scoped :: proc(t: ^testing.T) {
	//Given — path only on layer 1
	world_map := render_world_map_make(layer_count = 2)
	defer under_test.world_map_destroy(&world_map)
	under_test.world_map_set(&world_map, {0, 0}, Render_Tile.Path, 1)
	under_test.world_map_set(&world_map, {1, 0}, Render_Tile.Path, 1)
	under_test.world_map_set(&world_map, {1, 1}, Render_Tile.Path, 1)
	under_test.world_map_set(&world_map, {0, 1}, Render_Tile.Path, 1)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When
	layer_0_mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{1, 1},
		0,
		Render_Tile.Path,
		&cache,
	)
	layer_1_mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{1, 1},
		1,
		Render_Tile.Path,
		&cache,
	)

	//Then
	testing.expect_value(t, layer_0_mask, 0)
	testing.expect_value(t, layer_1_mask, 15)
}

@(test)
test_world_map_dual_grid_compute_mask_unloaded_chunk_inactive :: proc(t: ^testing.T) {
	//Given
	world_map := render_world_map_make()
	defer under_test.world_map_destroy(&world_map)
	cache: under_test._World_Map_Dual_Grid_Cache(Render_Tile)

	//When — no chunks loaded, so every corner is inactive
	mask := under_test._world_map_dual_grid_compute_mask(
		&world_map,
		{5, 5},
		0,
		Render_Tile.Path,
		&cache,
	)

	//Then
	testing.expect_value(t, mask, 0)
}
