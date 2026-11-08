package game

import "../../engine"

// PLATFORMER_COIN_TILES lists the coin positions in the base level.
PLATFORMER_COIN_TILES :: [?]engine.Tile_Position {
	{8, 39},
	{10, 39},
	{22, 37},
	{34, 39},
	{50, 37},
	{60, 39},
	{76, 37},
	{84, 39},
}

// PLATFORMER_BREAKABLE_TILES lists the breakable blocks in the base level.
PLATFORMER_BREAKABLE_TILES :: [?]engine.Tile_Position{{30, 38}, {31, 38}, {32, 38}}

// PLATFORMER_TORCH_TILES lists the animated torch tiles.
PLATFORMER_TORCH_TILES :: [?]engine.Tile_Position{{6, 38}, {46, 38}, {86, 38}}

// platformer_chunk_index maps a chunk position to the edit store index. It
// returns false for a chunk outside the world extent.
platformer_chunk_index :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) -> (
	index: int,
	found: bool,
) {
	if chunk_position.x < 0 ||
	   chunk_position.x >= PLATFORMER_WORLD_CHUNKS_X ||
	   chunk_position.y < 0 ||
	   chunk_position.y >= PLATFORMER_WORLD_CHUNKS_Y {
		return 0, false
	}
	return chunk_position.y * PLATFORMER_WORLD_CHUNKS_X + chunk_position.x, true
}

// platformer_chunk_load fills a new chunk from the edit store or the base level,
// then spawns its enemies.
platformer_chunk_load :: proc(user_data: rawptr, chunk_position: engine.Tile_Position) {
	world := (^Platformer_World)(user_data)
	if !platformer_chunk_restore(world, chunk_position) {
		platformer_chunk_paint_base(world, chunk_position)
	}
	platformer_chunk_spawn_enemies(world, chunk_position)
}

// platformer_chunk_unload saves the chunk tiles and removes its enemies.
platformer_chunk_unload :: proc(user_data: rawptr, chunk_position: engine.Tile_Position) {
	world := (^Platformer_World)(user_data)
	platformer_chunk_save(world, chunk_position)
	platformer_chunk_despawn_enemies(world, chunk_position)
}

// platformer_chunk_paint_base writes the level's base tiles into a chunk.
platformer_chunk_paint_base :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) {
	for layer in Platformer_Layer {
		for local_y in 0 ..< PLATFORMER_CHUNK_HEIGHT {
			for local_x in 0 ..< PLATFORMER_CHUNK_WIDTH {
				world_position := engine.Tile_Position {
					chunk_position.x * PLATFORMER_CHUNK_WIDTH + local_x,
					chunk_position.y * PLATFORMER_CHUNK_HEIGHT + local_y,
				}
				engine.world_map_set(
					&world.world_map,
					world_position,
					platformer_chunk_base_tile(world_position, layer),
					int(layer),
				)
			}
		}
	}
}

// platformer_chunk_save copies every layer of a chunk into the edit store. It
// returns false for a chunk outside the world extent.
platformer_chunk_save :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) -> bool {
	index, found := platformer_chunk_index(world, chunk_position)
	if !found {
		return false
	}
	state := &world.chunks[index]
	for layer in Platformer_Layer {
		for local_y in 0 ..< PLATFORMER_CHUNK_HEIGHT {
			for local_x in 0 ..< PLATFORMER_CHUNK_WIDTH {
				world_position := engine.Tile_Position {
					chunk_position.x * PLATFORMER_CHUNK_WIDTH + local_x,
					chunk_position.y * PLATFORMER_CHUNK_HEIGHT + local_y,
				}
				tile, tile_found := platformer_world_get(world, world_position, layer)
				if tile_found {
					state.tiles[int(layer)][local_y * PLATFORMER_CHUNK_WIDTH + local_x] = tile
				} else {
					state.tiles[int(layer)][local_y * PLATFORMER_CHUNK_WIDTH + local_x] = .Empty
				}
			}
		}
	}
	state.saved = true
	return true
}

// platformer_chunk_restore writes a saved chunk back into the map. It returns
// false when the chunk has no saved state.
platformer_chunk_restore :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) -> bool {
	index, found := platformer_chunk_index(world, chunk_position)
	if !found {
		return false
	}
	state := &world.chunks[index]
	if !state.saved {
		return false
	}
	for layer in Platformer_Layer {
		for local_y in 0 ..< PLATFORMER_CHUNK_HEIGHT {
			for local_x in 0 ..< PLATFORMER_CHUNK_WIDTH {
				world_position := engine.Tile_Position {
					chunk_position.x * PLATFORMER_CHUNK_WIDTH + local_x,
					chunk_position.y * PLATFORMER_CHUNK_HEIGHT + local_y,
				}
				tile := state.tiles[int(layer)][local_y * PLATFORMER_CHUNK_WIDTH + local_x]
				engine.world_map_set(&world.world_map, world_position, tile, int(layer))
			}
		}
	}
	return true
}

// platformer_chunk_base_tile returns the base tile for one world position and
// layer.
platformer_chunk_base_tile :: proc(
	position: engine.Tile_Position,
	layer: Platformer_Layer,
) -> Platformer_Tile {
	switch layer {
	case .Terrain:
		if position.y >= PLATFORMER_GROUND_ROW {
			return .Ground
		}
		if position.y == PLATFORMER_PLATFORM_ROW && _platformer_chunk_is_platform(position.x) {
			return .One_Way
		}
		return .Empty
	case .Objects:
		for coin in PLATFORMER_COIN_TILES {
			if coin == position {
				return .Coin
			}
		}
		for block in PLATFORMER_BREAKABLE_TILES {
			if block == position {
				return .Breakable
			}
		}
		for torch in PLATFORMER_TORCH_TILES {
			if torch == position {
				return .Torch
			}
		}
		if position == (engine.Tile_Position{52, 37}) {
			return .Door
		}
		if position == PLATFORMER_EXIT_TILE {
			return .Exit
		}
		return .Empty
	case .Decoration:
		return .Decor
	}
	return .Empty
}

// platformer_chunk_spawn_enemies adds the enemies that belong to a chunk.
platformer_chunk_spawn_enemies :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) {
	if chunk_position.y != PLATFORMER_WORLD_CHUNKS_Y - 1 || chunk_position.x == 0 {
		return
	}
	walker_tile := engine.Tile_Position {
		chunk_position.x * PLATFORMER_CHUNK_WIDTH + 7,
		PLATFORMER_GROUND_ROW - 1,
	}
	platformer_chunk_spawn_enemy(world, .Walker, walker_tile, chunk_position, 28)
	if chunk_position.x % 2 == 1 {
		hopper_tile := engine.Tile_Position {
			chunk_position.x * PLATFORMER_CHUNK_WIDTH + 4,
			PLATFORMER_GROUND_ROW - 1,
		}
		platformer_chunk_spawn_enemy(world, .Hopper, hopper_tile, chunk_position, 0)
	}
}

// platformer_chunk_spawn_enemy fills the first free enemy slot.
platformer_chunk_spawn_enemy :: proc(
	world: ^Platformer_World,
	kind: Platformer_Enemy_Kind,
	tile_position: engine.Tile_Position,
	chunk_position: engine.Tile_Position,
	speed: f32,
) -> bool {
	for index in 0 ..< len(world.enemies) {
		enemy := &world.enemies[index]
		if enemy.active {
			continue
		}
		position := platformer_world_tile_center(world, tile_position)
		enemy^ = Platformer_Enemy {
			kind      = kind,
			position  = position,
			velocity  = {speed, 0},
			home      = position,
			chunk     = chunk_position,
			active    = true,
			hop_timer = PLATFORMER_HOP_PERIOD / 2,
		}
		world.enemy_count += 1
		return true
	}
	return false
}

// platformer_chunk_despawn_enemies removes the enemies that belong to a chunk.
platformer_chunk_despawn_enemies :: proc(
	world: ^Platformer_World,
	chunk_position: engine.Tile_Position,
) {
	for index in 0 ..< len(world.enemies) {
		enemy := &world.enemies[index]
		if !enemy.active || enemy.chunk != chunk_position {
			continue
		}
		enemy.active = false
		world.enemy_count = max(world.enemy_count - 1, 0)
	}
}

@(private)
_platformer_chunk_is_platform :: proc(tile_x: int) -> bool {
	return(
		(tile_x >= 20 && tile_x <= 25) ||
		(tile_x >= 48 && tile_x <= 54) ||
		(tile_x >= 74 && tile_x <= 79) \
	)
}
