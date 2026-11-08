package game

import "../../engine"
import "base:runtime"

// Roguelike slice constants. The floor, rooms, and monsters use fixed arrays, so
// a turn allocates only the short-lived path scratch.
ROGUELIKE_MAP_WIDTH :: 40
ROGUELIKE_MAP_HEIGHT :: 30
ROGUELIKE_TILE_SIZE :: 32
ROGUELIKE_CHUNK_SIZE :: 16
ROGUELIKE_MAX_ROOMS :: 10
ROGUELIKE_MAX_MONSTERS :: 8
ROGUELIKE_MONSTER_COUNT :: 6
ROGUELIKE_MAX_INVENTORY :: 4
ROGUELIKE_FOV_RADIUS :: 8
ROGUELIKE_PLAYER_HP :: 12
ROGUELIKE_PLAYER_DAMAGE :: 2
ROGUELIKE_POTION_HEAL :: 4
ROGUELIKE_DEFAULT_SEED :: u64(7)
ROGUELIKE_SAVE_VERSION :: 2
ROGUELIKE_SAVE_FILE :: "roguelike.json"

// Roguelike_Tile is one floor tile. Only a wall blocks movement and sight.
Roguelike_Tile :: enum {
	Wall,
	Floor,
	Stairs,
}

// Roguelike_State is the run state. The zero value is a fresh run.
Roguelike_State :: enum {
	Playing,
	Won,
	Lost,
}

// Roguelike_Monster_Kind names the three monster types on the floor.
Roguelike_Monster_Kind :: enum {
	Rat,
	Slime,
	Brute,
}

// Roguelike_Item_Kind names an item the player can carry.
Roguelike_Item_Kind :: enum {
	Potion,
}

// Roguelike_ActionResult reports what one player action did. The scene turns it
// into a short message.
Roguelike_ActionResult :: enum {
	None,
	Moved,
	Blocked,
	Attacked,
	Monster_Slain,
	Picked_Up,
	Drank,
	Waited,
	Won,
	Lost,
}

// Roguelike_Player is the player state. hp and max_hp are hit points.
Roguelike_Player :: struct {
	position: engine.Tile_Position,
	hp:       int,
	max_hp:   int,
}

// Roguelike_Monster is one monster on the floor. Dead monsters stay in the array
// so the turn order stays fixed.
Roguelike_Monster :: struct {
	kind:     Roguelike_Monster_Kind,
	position: engine.Tile_Position,
	hp:       int,
	max_hp:   int,
	damage:   int,
	alive:    bool,
}

// Roguelike_Item is the one item on the floor.
Roguelike_Item :: struct {
	kind:     Roguelike_Item_Kind,
	position: engine.Tile_Position,
	taken:    bool,
}

// Roguelike_Room is one rectangular room in tiles. x and y are the top-left
// tile.
Roguelike_Room :: struct {
	x: int,
	y: int,
	w: int,
	h: int,
}

// Roguelike_World is the whole floor state outside rendering.
Roguelike_World :: struct {
	// terrain is the source of truth for the saved floor. tile_map mirrors it
	// for engine ray and path queries.
	terrain:         [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]Roguelike_Tile,
	tile_map:        engine.World_Map(Roguelike_Tile),
	explored:        [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]bool,
	visible:         [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]bool,
	player:          Roguelike_Player,
	monsters:        [ROGUELIKE_MAX_MONSTERS]Roguelike_Monster,
	monster_count:   int,
	item:            Roguelike_Item,
	inventory:       [ROGUELIKE_MAX_INVENTORY]Roguelike_Item_Kind,
	inventory_count: int,
	stairs:          engine.Tile_Position,
	turn:            int,
	// floor_seed is the seed that built the floor. Version 1 saves have no such
	// field, so they load with zero.
	floor_seed:      u64,
	state:           Roguelike_State,
	// fov_rays counts the sight queries in the last field-of-view update.
	fov_rays:        int,
	allocator:       runtime.Allocator,
}

// Roguelike_Save is the JSON save shape. It leaves the chunked map out and keeps
// the plain terrain array, so one file rebuilds the floor on load.
Roguelike_Save :: struct {
	terrain:         [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]Roguelike_Tile,
	explored:        [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]bool,
	visible:         [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]bool,
	player:          Roguelike_Player,
	monsters:        [ROGUELIKE_MAX_MONSTERS]Roguelike_Monster,
	monster_count:   int,
	item:            Roguelike_Item,
	inventory:       [ROGUELIKE_MAX_INVENTORY]Roguelike_Item_Kind,
	inventory_count: int,
	stairs:          engine.Tile_Position,
	turn:            int,
	state:           Roguelike_State,
	// floor_seed is the version 2 field. A version 1 fixture defaults it to
	// zero.
	floor_seed:      u64,
}

@(private)
_Roguelike_Rng :: struct {
	state: u64,
}

// roguelike_world_init creates the empty map and generates one floor from seed.
// The allocator owns the map chunks. Call roguelike_world_destroy when done.
roguelike_world_init :: proc(world: ^Roguelike_World, seed: u64, allocator: runtime.Allocator) {
	world^ = {}
	world.allocator = allocator

	extent := engine.Tile_Position {
		(ROGUELIKE_MAP_WIDTH + ROGUELIKE_CHUNK_SIZE - 1) / ROGUELIKE_CHUNK_SIZE,
		(ROGUELIKE_MAP_HEIGHT + ROGUELIKE_CHUNK_SIZE - 1) / ROGUELIKE_CHUNK_SIZE,
	}
	engine.world_map_init(
		&world.tile_map,
		engine.World_Map_Config(Roguelike_Tile) {
			tile_size = ROGUELIKE_TILE_SIZE,
			layer_count = 1,
			chunk_width = ROGUELIKE_CHUNK_SIZE,
			chunk_height = ROGUELIKE_CHUNK_SIZE,
			extent = extent,
			allocator = allocator,
		},
	)
	roguelike_world_generate(world, seed)
}

// roguelike_world_destroy frees the chunked map. The arena frees the rest.
roguelike_world_destroy :: proc(world: ^Roguelike_World) {
	engine.world_map_destroy(&world.tile_map)
	world^ = {}
}

// roguelike_world_generate replaces the floor with a new seeded room-and-
// corridor layout. It reuses the existing chunked map and allocates nothing.
roguelike_world_generate :: proc(world: ^Roguelike_World, seed: u64) {
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			roguelike_world_set_tile(world, {col, row}, .Wall)
			world.explored[row][col] = false
			world.visible[row][col] = false
		}
	}

	world.monsters = {}
	world.monster_count = 0
	world.item = {}
	world.inventory = {}
	world.inventory_count = 0
	world.stairs = {}

	rng := _Roguelike_Rng {
		state = seed ~ 0x9e3779b97f4a7c15,
	}
	rooms: [ROGUELIKE_MAX_ROOMS]Roguelike_Room
	room_count := 0
	for _ in 0 ..< 80 {
		if room_count >= 8 {
			break
		}
		width := _roguelike_rng_range(&rng, 4, 8)
		height := _roguelike_rng_range(&rng, 3, 6)
		room := Roguelike_Room {
			x = _roguelike_rng_range(&rng, 1, ROGUELIKE_MAP_WIDTH - width - 2),
			y = _roguelike_rng_range(&rng, 1, ROGUELIKE_MAP_HEIGHT - height - 2),
			w = width,
			h = height,
		}
		overlaps := false
		for index in 0 ..< room_count {
			if _roguelike_rooms_overlap(room, rooms[index]) {
				overlaps = true
				break
			}
		}
		if overlaps {
			continue
		}
		rooms[room_count] = room
		room_count += 1
	}
	assert(room_count >= 2, "roguelike_world_generate: two rooms must fit on the floor")

	for room in rooms[:room_count] {
		for row in room.y ..< room.y + room.h {
			for col in room.x ..< room.x + room.w {
				roguelike_world_set_tile(world, {col, row}, .Floor)
			}
		}
	}
	for index in 1 ..< room_count {
		start := _roguelike_room_center(rooms[index - 1])
		goal := _roguelike_room_center(rooms[index])
		_roguelike_carve_corridor(world, start, goal, index % 2 == 0)
	}

	world.player = {
		position = _roguelike_room_center(rooms[0]),
		hp       = ROGUELIKE_PLAYER_HP,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	world.stairs = _roguelike_room_center(rooms[room_count - 1])
	roguelike_world_set_tile(world, world.stairs, .Stairs)

	world.item = {
		kind     = .Potion,
		position = _roguelike_world_first_free_tile(world, rooms[room_count / 2]),
	}
	world.monster_count = min(ROGUELIKE_MONSTER_COUNT, room_count - 1)
	for index in 0 ..< world.monster_count {
		room_index := 1 + index % (room_count - 1)
		kind := Roguelike_Monster_Kind(index % 3)
		hp, damage := _roguelike_monster_stats(kind)
		world.monsters[index] = {
			kind     = kind,
			position = _roguelike_world_first_free_tile(world, rooms[room_index]),
			hp       = hp,
			max_hp   = hp,
			damage   = damage,
			alive    = true,
		}
	}

	world.turn = 0
	world.floor_seed = seed
	world.state = .Playing
	world.fov_rays = 0
	roguelike_world_update_fov(world)
}

// roguelike_world_reset rebuilds the floor from seed. It keeps the map and the
// allocator.
roguelike_world_reset :: proc(world: ^Roguelike_World, seed: u64) {
	roguelike_world_generate(world, seed)
}

// roguelike_world_tile_in_bounds reports whether a tile is on the floor.
roguelike_world_tile_in_bounds :: proc(position: engine.Tile_Position) -> bool {
	return(
		position.x >= 0 &&
		position.x < ROGUELIKE_MAP_WIDTH &&
		position.y >= 0 &&
		position.y < ROGUELIKE_MAP_HEIGHT \
	)
}

// roguelike_world_tile_at returns the terrain tile. An off-floor position reads
// as a wall.
roguelike_world_tile_at :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
) -> Roguelike_Tile {
	if !roguelike_world_tile_in_bounds(position) {
		return .Wall
	}
	return world.terrain[position.y][position.x]
}

// roguelike_world_tile_walkable_at reports whether a tile can hold a creature.
roguelike_world_tile_walkable_at :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
) -> bool {
	return(
		roguelike_world_tile_in_bounds(position) &&
		roguelike_world_tile_at(world, position) != .Wall \
	)
}

// roguelike_world_tile_visible reports whether the player sees a tile now.
roguelike_world_tile_visible :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
) -> bool {
	return roguelike_world_tile_in_bounds(position) && world.visible[position.y][position.x]
}

// roguelike_monster_visible reports whether a living monster is in view.
roguelike_monster_visible :: proc(world: ^Roguelike_World, index: int) -> bool {
	if index < 0 || index >= world.monster_count {
		return false
	}
	monster := world.monsters[index]
	return monster.alive && roguelike_world_tile_visible(world, monster.position)
}

// roguelike_world_monster_at returns the living monster on a tile, or -1.
roguelike_world_monster_at :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
) -> int {
	for index in 0 ..< world.monster_count {
		monster := world.monsters[index]
		if monster.alive && monster.position == position {
			return index
		}
	}
	return -1
}

// roguelike_world_alive_monsters returns the number of living monsters.
roguelike_world_alive_monsters :: proc(world: ^Roguelike_World) -> int {
	count := 0
	for index in 0 ..< world.monster_count {
		if world.monsters[index].alive {
			count += 1
		}
	}
	return count
}

// roguelike_world_item_name returns the label for an item kind.
roguelike_world_item_name :: proc(kind: Roguelike_Item_Kind) -> string {
	switch kind {
	case .Potion:
		return "Potion"
	}
	return "Item"
}

// roguelike_world_update_fov rebuilds the visible set from the player tile. A
// wall is visible and blocks every tile behind it. Explored tiles stay explored.
roguelike_world_update_fov :: proc(world: ^Roguelike_World) {
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			world.visible[row][col] = false
		}
	}

	origin := _roguelike_tile_center(world.player.position)
	radius_squared := ROGUELIKE_FOV_RADIUS * ROGUELIKE_FOV_RADIUS
	world.fov_rays = 0
	for offset_y in -ROGUELIKE_FOV_RADIUS ..= ROGUELIKE_FOV_RADIUS {
		for offset_x in -ROGUELIKE_FOV_RADIUS ..= ROGUELIKE_FOV_RADIUS {
			if offset_x * offset_x + offset_y * offset_y > radius_squared {
				continue
			}
			target := engine.Tile_Position {
				world.player.position.x + offset_x,
				world.player.position.y + offset_y,
			}
			if !roguelike_world_tile_in_bounds(target) {
				continue
			}
			if offset_x == 0 && offset_y == 0 {
				world.visible[target.y][target.x] = true
				continue
			}

			target_center := _roguelike_tile_center(target)
			direction := target_center - origin
			distance := engine.vec_length(direction)
			if distance <= 0 {
				world.visible[target.y][target.x] = true
				continue
			}
			ray := engine.Ray {
				origin       = origin,
				direction    = direction,
				max_distance = distance,
			}
			_, hit_tile, found := engine.ray_world_map(
				&world.tile_map,
				ray,
				roguelike_tile_blocks_sight,
			)
			world.fov_rays += 1
			if !found || hit_tile == target {
				world.visible[target.y][target.x] = true
			}
		}
	}

	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			if world.visible[row][col] {
				world.explored[row][col] = true
			}
		}
	}
}

// roguelike_world_player_move moves one cardinal step. A wall blocks without a
// turn. A monster takes the hit. A step onto the stairs wins the run. Monster
// path scratch comes from allocator and is freed before the turn returns.
roguelike_world_player_move :: proc(
	world: ^Roguelike_World,
	direction: engine.Tile_Position,
	allocator := context.temp_allocator,
) -> Roguelike_ActionResult {
	if world.state != .Playing {
		return .None
	}
	if abs(direction.x) + abs(direction.y) != 1 {
		return .None
	}
	target := world.player.position + direction
	if !roguelike_world_tile_walkable_at(world, target) {
		return .Blocked
	}

	monster_index := roguelike_world_monster_at(world, target)
	if monster_index >= 0 {
		monster := &world.monsters[monster_index]
		monster.hp = max(monster.hp - ROGUELIKE_PLAYER_DAMAGE, 0)
		result := Roguelike_ActionResult.Attacked
		if monster.hp <= 0 {
			monster.alive = false
			result = .Monster_Slain
		}
		roguelike_world_advance_turn(world, allocator)
		if world.state == .Lost {
			return .Lost
		}
		return result
	}

	world.player.position = target
	if target == world.stairs {
		world.state = .Won
		world.turn += 1
		roguelike_world_update_fov(world)
		return .Won
	}

	result := Roguelike_ActionResult.Moved
	if !world.item.taken && world.item.position == target {
		if world.inventory_count < ROGUELIKE_MAX_INVENTORY {
			world.inventory[world.inventory_count] = world.item.kind
			world.inventory_count += 1
			world.item.taken = true
			result = .Picked_Up
		}
	}
	roguelike_world_advance_turn(world, allocator)
	if world.state == .Lost {
		return .Lost
	}
	return result
}

// roguelike_world_player_wait spends one turn without moving.
roguelike_world_player_wait :: proc(
	world: ^Roguelike_World,
	allocator := context.temp_allocator,
) -> Roguelike_ActionResult {
	if world.state != .Playing {
		return .None
	}
	roguelike_world_advance_turn(world, allocator)
	if world.state == .Lost {
		return .Lost
	}
	return .Waited
}

// roguelike_world_use_item drinks the item in one inventory slot and spends one
// turn. It returns .None when the slot is empty.
roguelike_world_use_item :: proc(
	world: ^Roguelike_World,
	index: int,
	allocator := context.temp_allocator,
) -> Roguelike_ActionResult {
	if world.state != .Playing || index < 0 || index >= world.inventory_count {
		return .None
	}
	kind := world.inventory[index]
	switch kind {
	case .Potion:
		world.player.hp = min(world.player.hp + ROGUELIKE_POTION_HEAL, world.player.max_hp)
	}
	for slot in index ..< world.inventory_count - 1 {
		world.inventory[slot] = world.inventory[slot + 1]
	}
	world.inventory_count -= 1
	roguelike_world_advance_turn(world, allocator)
	if world.state == .Lost {
		return .Lost
	}
	return .Drank
}

// roguelike_world_travel_step takes one step along the shortest path to the
// stairs. A monster on the next tile is attacked instead. The path slice comes
// from allocator and is freed before the call returns.
roguelike_world_travel_step :: proc(
	world: ^Roguelike_World,
	allocator := context.temp_allocator,
) -> Roguelike_ActionResult {
	if world.state != .Playing {
		return .None
	}
	path, found := engine.pathfinding_find_path(
		&world.tile_map,
		world.player.position,
		world.stairs,
		roguelike_world_bounds(),
		roguelike_tile_walkable,
		{allow_diagonal = false, allocator = allocator},
	)
	if !found || len(path) < 2 {
		if path != nil {
			delete(path, allocator)
		}
		return .Blocked
	}
	direction := path[1] - world.player.position
	delete(path, allocator)
	return roguelike_world_player_move(world, direction, allocator)
}

// roguelike_world_bounds returns the inclusive tile search area.
roguelike_world_bounds :: proc() -> engine.Path_Bounds {
	return {min = {0, 0}, max = {ROGUELIKE_MAP_WIDTH - 1, ROGUELIKE_MAP_HEIGHT - 1}}
}

// roguelike_tile_walkable is the path callback. A wall and an off-map tile are
// both blocked.
roguelike_tile_walkable :: proc(
	world_map: ^engine.World_Map(Roguelike_Tile),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	return found && tile != .Wall
}

// roguelike_tile_blocks_sight is the field-of-view callback.
roguelike_tile_blocks_sight :: proc(
	world_map: ^engine.World_Map(Roguelike_Tile),
	position: engine.Tile_Position,
) -> bool {
	tile, found := engine.world_map_get(world_map, position)
	return !found || tile == .Wall
}

// roguelike_world_snapshot copies the saved fields out of the world.
roguelike_world_snapshot :: proc(world: ^Roguelike_World) -> Roguelike_Save {
	return {
		terrain = world.terrain,
		explored = world.explored,
		visible = world.visible,
		player = world.player,
		monsters = world.monsters,
		monster_count = world.monster_count,
		item = world.item,
		inventory = world.inventory,
		inventory_count = world.inventory_count,
		stairs = world.stairs,
		turn = world.turn,
		state = world.state,
		floor_seed = world.floor_seed,
	}
}

// roguelike_world_migrate upgrades saved data to version 2. Version 1 has no
// floor_seed field, so it keeps zero.
roguelike_world_migrate :: proc(save: ^Roguelike_Save, saved_version: u32) {
	if saved_version < 2 {
		save.floor_seed = 0
	}
}

// roguelike_world_save writes the floor under the app save root at version 2.
roguelike_world_save :: proc(world: ^Roguelike_World) -> engine.Save_Error {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, ROGUELIKE_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, roguelike_world_snapshot(world), ROGUELIKE_SAVE_VERSION)
}

// roguelike_world_load reads a saved floor. A failed read leaves the world
// unchanged.
roguelike_world_load :: proc(
	world: ^Roguelike_World,
) -> (
	saved_version: u32,
	err: engine.Save_Error,
) {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, ROGUELIKE_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return 0, path_error
	}
	loaded: Roguelike_Save
	saved_version, err = engine.save_read_file(path, &loaded, ROGUELIKE_SAVE_VERSION)
	if engine.save_error_ok(err) {
		roguelike_world_migrate(&loaded, saved_version)
		roguelike_world_apply_save(world, loaded)
	}
	return saved_version, err
}

@(private)
roguelike_world_advance_turn :: proc(world: ^Roguelike_World, allocator: runtime.Allocator) {
	roguelike_world_run_monsters(world, allocator)
	world.turn += 1
	if world.player.hp <= 0 {
		world.player.hp = 0
		world.state = .Lost
	}
	roguelike_world_update_fov(world)
}

@(private)
roguelike_world_run_monsters :: proc(world: ^Roguelike_World, allocator: runtime.Allocator) {
	for index in 0 ..< world.monster_count {
		if world.state != .Playing {
			break
		}
		_roguelike_world_monster_turn(world, index, allocator)
	}
}

// _roguelike_world_monster_turn is one monster turn. Keeping the body in a
// small procedure makes the fixed turn order easy to read.
@(private)
_roguelike_world_monster_turn :: proc(
	world: ^Roguelike_World,
	index: int,
	allocator: runtime.Allocator,
) {
	monster := &world.monsters[index]
	if !monster.alive {
		return
	}

	if _roguelike_tile_distance(monster.position, world.player.position) <= 1 {
		world.player.hp = max(world.player.hp - monster.damage, 0)
		return
	}

	path, found := engine.pathfinding_find_path(
		&world.tile_map,
		monster.position,
		world.player.position,
		roguelike_world_bounds(),
		roguelike_tile_walkable,
		{allow_diagonal = false, allocator = allocator},
	)
	if found && len(path) >= 2 {
		next := path[1]
		if next != world.player.position && roguelike_world_monster_at(world, next) < 0 {
			if roguelike_world_tile_walkable_at(world, next) {
				monster.position = next
			}
		}
	}
	delete(path, allocator)
}

@(private)
roguelike_world_apply_save :: proc(world: ^Roguelike_World, save: Roguelike_Save) {
	world.terrain = save.terrain
	world.explored = save.explored
	world.visible = save.visible
	world.player = save.player
	world.monsters = save.monsters
	world.monster_count = save.monster_count
	world.item = save.item
	world.inventory = save.inventory
	world.inventory_count = save.inventory_count
	world.stairs = save.stairs
	world.turn = save.turn
	world.state = save.state
	world.floor_seed = save.floor_seed

	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			_ = engine.world_map_set(&world.tile_map, {col, row}, world.terrain[row][col])
		}
	}
	roguelike_world_update_fov(world)
}

// roguelike_world_set_tile writes one tile to the terrain array and the chunked
// map. The test helpers use it to build a small controlled floor.
@(private)
roguelike_world_set_tile :: proc(
	world: ^Roguelike_World,
	position: engine.Tile_Position,
	tile: Roguelike_Tile,
) {
	if !roguelike_world_tile_in_bounds(position) {
		return
	}
	world.terrain[position.y][position.x] = tile
	_ = engine.world_map_set(&world.tile_map, position, tile)
}

@(private)
_roguelike_tile_center :: proc(position: engine.Tile_Position) -> engine.Vec2 {
	return {
		f32(position.x) * ROGUELIKE_TILE_SIZE + ROGUELIKE_TILE_SIZE / 2,
		f32(position.y) * ROGUELIKE_TILE_SIZE + ROGUELIKE_TILE_SIZE / 2,
	}
}

@(private)
_roguelike_tile_distance :: proc(a, b: engine.Tile_Position) -> int {
	return abs(a.x - b.x) + abs(a.y - b.y)
}

@(private)
_roguelike_rng_next :: proc(rng: ^_Roguelike_Rng) -> u32 {
	rng.state = rng.state * 6364136223846793005 + 1442695040888963407
	return u32(rng.state >> 33)
}

@(private)
_roguelike_rng_range :: proc(rng: ^_Roguelike_Rng, minimum, maximum: int) -> int {
	if maximum <= minimum {
		return minimum
	}
	span := u32(maximum - minimum + 1)
	return minimum + int(_roguelike_rng_next(rng) % span)
}

@(private)
_roguelike_rooms_overlap :: proc(a, b: Roguelike_Room) -> bool {
	return a.x - 1 < b.x + b.w && a.x + a.w + 1 > b.x && a.y - 1 < b.y + b.h && a.y + a.h + 1 > b.y
}

@(private)
_roguelike_room_center :: proc(room: Roguelike_Room) -> engine.Tile_Position {
	return {room.x + room.w / 2, room.y + room.h / 2}
}

@(private)
_roguelike_carve_corridor :: proc(
	world: ^Roguelike_World,
	start, goal: engine.Tile_Position,
	horizontal_first: bool,
) {
	if horizontal_first {
		_roguelike_carve_horizontal(world, start.x, goal.x, start.y)
		_roguelike_carve_vertical(world, start.y, goal.y, goal.x)
	} else {
		_roguelike_carve_vertical(world, start.y, goal.y, start.x)
		_roguelike_carve_horizontal(world, start.x, goal.x, goal.y)
	}
}

@(private)
_roguelike_carve_horizontal :: proc(world: ^Roguelike_World, from_x, to_x, row: int) {
	start := min(from_x, to_x)
	end := max(from_x, to_x)
	for col in start ..= end {
		roguelike_world_set_tile(world, {col, row}, .Floor)
	}
}

@(private)
_roguelike_carve_vertical :: proc(world: ^Roguelike_World, from_y, to_y, col: int) {
	start := min(from_y, to_y)
	end := max(from_y, to_y)
	for row in start ..= end {
		roguelike_world_set_tile(world, {col, row}, .Floor)
	}
}

@(private)
_roguelike_monster_stats :: proc(kind: Roguelike_Monster_Kind) -> (hp: int, damage: int) {
	switch kind {
	case .Rat:
		return 2, 1
	case .Slime:
		return 3, 1
	case .Brute:
		return 5, 2
	}
	return 2, 1
}

@(private)
_roguelike_world_first_free_tile :: proc(
	world: ^Roguelike_World,
	room: Roguelike_Room,
) -> engine.Tile_Position {
	for row in room.y ..< room.y + room.h {
		for col in room.x ..< room.x + room.w {
			position := engine.Tile_Position{col, row}
			if position == world.player.position || position == world.stairs {
				continue
			}
			if roguelike_world_monster_at(world, position) >= 0 {
				continue
			}
			if !world.item.taken && world.item.position == position {
				continue
			}
			if roguelike_world_tile_walkable_at(world, position) {
				return position
			}
		}
	}
	return _roguelike_room_center(room)
}
