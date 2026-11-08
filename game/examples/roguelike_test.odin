#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

// Roguelike_Save_V1 is the version 1 save shape. It lacks the floor_seed field
// that version 2 adds.
Roguelike_Save_V1 :: struct {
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
}

@(test)
roguelike_floor_connects_start_to_stairs_over_100_seeds :: proc(t: ^testing.T) {
	// Given one hundred generated floors
	for seed_index in 0 ..< 100 {
		world: Roguelike_World
		roguelike_world_init(&world, u64(seed_index), context.allocator)

		// When each floor floods out from the player tile
		visited: [ROGUELIKE_MAP_HEIGHT][ROGUELIKE_MAP_WIDTH]bool
		queue: [ROGUELIKE_MAP_WIDTH * ROGUELIKE_MAP_HEIGHT]engine.Tile_Position
		head := 0
		tail := 0
		start := world.player.position
		visited[start.y][start.x] = true
		queue[tail] = start
		tail += 1
		offsets := [4]engine.Tile_Position{{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
		for head < tail {
			current := queue[head]
			head += 1
			for offset in offsets {
				next := current + offset
				if !roguelike_world_tile_in_bounds(next) || visited[next.y][next.x] {
					continue
				}
				if !roguelike_world_tile_walkable_at(&world, next) {
					continue
				}
				visited[next.y][next.x] = true
				queue[tail] = next
				tail += 1
			}
		}

		// Then the stairs are reachable
		testing.expectf(
			t,
			visited[world.stairs.y][world.stairs.x],
			"seed %d must connect the player to the stairs",
			seed_index,
		)
		roguelike_world_destroy(&world)
	}
}

@(test)
roguelike_wall_hides_a_tile_and_a_monster :: proc(t: ^testing.T) {
	// Given a player, a wall, and a monster in a straight line
	world: Roguelike_World
	roguelike_world_init(&world, 3, context.allocator)
	defer roguelike_world_destroy(&world)
	_roguelike_test_fill_floor(&world, .Wall)
	roguelike_world_set_tile(&world, {1, 1}, .Floor)
	roguelike_world_set_tile(&world, {2, 1}, .Wall)
	roguelike_world_set_tile(&world, {3, 1}, .Floor)
	world.player = {
		position = {1, 1},
		hp       = ROGUELIKE_PLAYER_HP,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	world.stairs = {8, 8}
	world.monster_count = 1
	world.monsters[0] = {
		kind     = .Rat,
		position = {3, 1},
		hp       = 2,
		max_hp   = 2,
		damage   = 1,
		alive    = true,
	}

	// When the field of view updates through the wall
	roguelike_world_update_fov(&world)

	// Then the wall is seen but the tile and the monster behind it are hidden
	testing.expect(t, world.visible[1][2], "the wall itself must be visible")
	testing.expect(t, !world.visible[1][3], "the tile behind the wall must be hidden")
	testing.expect(
		t,
		!roguelike_monster_visible(&world, 0),
		"the monster behind the wall must be hidden",
	)

	// When the wall opens
	roguelike_world_set_tile(&world, {2, 1}, .Floor)
	roguelike_world_update_fov(&world)

	// Then the tile and the monster come into view
	testing.expect(t, world.visible[1][3], "the open tile must be visible")
	testing.expect(t, roguelike_monster_visible(&world, 0), "the monster must be visible")
}

@(test)
roguelike_monster_paths_around_a_wall_and_takes_a_turn :: proc(t: ^testing.T) {
	// Given a room split by a wall with one gap on the bottom row
	world: Roguelike_World
	roguelike_world_init(&world, 5, context.allocator)
	defer roguelike_world_destroy(&world)
	_roguelike_test_fill_floor(&world, .Wall)
	for row in 1 ..= 5 {
		for col in 1 ..= 8 {
			roguelike_world_set_tile(&world, {col, row}, .Floor)
		}
	}
	for row in 1 ..= 4 {
		roguelike_world_set_tile(&world, {4, row}, .Wall)
	}
	world.player = {
		position = {1, 1},
		hp       = ROGUELIKE_PLAYER_HP,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	world.stairs = {8, 1}
	world.monster_count = 1
	world.monsters[0] = {
		kind     = .Rat,
		position = {6, 1},
		hp       = 2,
		max_hp   = 2,
		damage   = 1,
		alive    = true,
	}
	roguelike_world_update_fov(&world)
	start := world.monsters[0].position

	// When one turn runs
	result := roguelike_world_player_wait(&world)

	// Then the monster took a step and stayed on a floor tile
	testing.expect_value(t, result, Roguelike_ActionResult.Waited)
	testing.expect(t, world.monsters[0].position != start, "the monster must take a turn and move")
	testing.expect(
		t,
		roguelike_world_tile_walkable_at(&world, world.monsters[0].position),
		"the monster must not walk into a wall",
	)

	// When more turns run
	used_gap := false
	for _ in 0 ..< 20 {
		if _roguelike_test_tile_distance(world.monsters[0].position, world.player.position) <= 1 {
			break
		}
		_ = roguelike_world_player_wait(&world)
		if world.monsters[0].position.y == 5 {
			used_gap = true
		}
	}

	// Then the monster walked around the wall through the bottom gap
	testing.expect(t, used_gap, "the monster must use the wall gap")
	testing.expectf(
		t,
		_roguelike_test_tile_distance(world.monsters[0].position, world.player.position) <= 1,
		"the monster must reach the player",
	)
}

@(test)
roguelike_v1_save_migrates_to_v2_with_default_seed :: proc(t: ^testing.T) {
	// Given a world after three turns, encoded in the version 1 shape
	world: Roguelike_World
	roguelike_world_init(&world, ROGUELIKE_DEFAULT_SEED, context.allocator)
	defer roguelike_world_destroy(&world)
	for _ in 0 ..< 3 {
		_ = roguelike_world_player_wait(&world)
	}
	save := roguelike_world_snapshot(&world)
	v1 := _roguelike_test_save_as_v1(save)

	bytes, encode_error := engine.save_encode(v1, 1)
	testing.expect(t, engine.save_error_ok(encode_error), "the v1 floor must encode")
	defer delete(bytes)

	// When the bytes load at version 2 and the migration runs
	loaded: Roguelike_Save
	version, decode_error := engine.save_decode(bytes, &loaded, ROGUELIKE_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(decode_error), "the v1 floor must decode at v2")
	testing.expect_value(t, version, u32(1))
	roguelike_world_migrate(&loaded, version)

	// Then the new field holds the version 1 default and the old state is kept
	testing.expect_value(t, loaded.floor_seed, u64(0))
	testing.expect_value(t, loaded.terrain, save.terrain)
	testing.expect_value(t, loaded.explored, save.explored)
	testing.expect_value(t, loaded.player, save.player)
	testing.expect_value(t, loaded.monsters, save.monsters)
	testing.expect_value(t, loaded.monster_count, save.monster_count)
	testing.expect_value(t, loaded.item, save.item)
	testing.expect_value(t, loaded.stairs, save.stairs)
	testing.expect_value(t, loaded.turn, save.turn)
	testing.expect_value(t, loaded.state, save.state)
}

@(test)
roguelike_v2_save_round_trips_floor_seed :: proc(t: ^testing.T) {
	// Given a world that has moved and spent a turn
	world: Roguelike_World
	roguelike_world_init(&world, ROGUELIKE_DEFAULT_SEED, context.allocator)
	defer roguelike_world_destroy(&world)
	_ = roguelike_world_player_wait(&world)
	save := roguelike_world_snapshot(&world)
	testing.expect(t, save.floor_seed != 0, "the seed must be set")

	// When the world is encoded and decoded at version 2
	bytes, encode_error := engine.save_encode(save, ROGUELIKE_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the floor must encode")
	defer delete(bytes)

	loaded: Roguelike_Save
	version, decode_error := engine.save_decode(bytes, &loaded, ROGUELIKE_SAVE_VERSION)
	fmt.printfln("roguelike save: %d bytes", len(bytes))

	// Then the new field and the rest of the floor round-trip
	testing.expect(t, engine.save_error_ok(decode_error), "the floor must decode")
	testing.expect_value(t, version, u32(ROGUELIKE_SAVE_VERSION))
	testing.expect_value(t, loaded.floor_seed, save.floor_seed)
	testing.expect_value(t, loaded, save)
}

@(test)
roguelike_player_picks_up_and_drinks_the_potion :: proc(t: ^testing.T) {
	// Given a short corridor with a potion and a hurt player
	world: Roguelike_World
	roguelike_world_init(&world, 9, context.allocator)
	defer roguelike_world_destroy(&world)
	_roguelike_test_fill_floor(&world, .Wall)
	for col in 1 ..= 4 {
		roguelike_world_set_tile(&world, {col, 1}, .Floor)
	}
	world.player = {
		position = {1, 1},
		hp       = 5,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	world.stairs = {4, 1}
	world.monster_count = 0
	world.item = {
		kind     = .Potion,
		position = {2, 1},
	}

	// When the player steps on the potion
	pickup := roguelike_world_player_move(&world, {1, 0})

	// Then the inventory fills and the floor item is taken
	testing.expect_value(t, pickup, Roguelike_ActionResult.Picked_Up)
	testing.expect_value(t, world.inventory_count, 1)
	testing.expect(t, world.item.taken, "the floor item must be taken")

	// When the player drinks the potion
	drink := roguelike_world_use_item(&world, 0)

	// Then the potion heals and the slot empties
	testing.expect_value(t, drink, Roguelike_ActionResult.Drank)
	testing.expect_value(t, world.player.hp, 5 + ROGUELIKE_POTION_HEAL)
	testing.expect_value(t, world.inventory_count, 0)
}

@(test)
roguelike_zero_hit_points_loses_the_run :: proc(t: ^testing.T) {
	// Given a player with one hit point next to a brute
	world: Roguelike_World
	roguelike_world_init(&world, 11, context.allocator)
	defer roguelike_world_destroy(&world)
	_roguelike_test_fill_floor(&world, .Wall)
	for col in 1 ..= 3 {
		roguelike_world_set_tile(&world, {col, 1}, .Floor)
	}
	world.player = {
		position = {1, 1},
		hp       = 1,
		max_hp   = ROGUELIKE_PLAYER_HP,
	}
	world.stairs = {3, 1}
	world.monster_count = 1
	world.monsters[0] = {
		kind     = .Brute,
		position = {2, 1},
		hp       = 5,
		max_hp   = 5,
		damage   = 2,
		alive    = true,
	}

	// When the player waits and the brute attacks
	result := roguelike_world_player_wait(&world)

	// Then hit points reach zero and the run is lost
	testing.expect_value(t, result, Roguelike_ActionResult.Lost)
	testing.expect_value(t, world.player.hp, 0)
	testing.expect_value(t, world.state, Roguelike_State.Lost)
}

@(test)
roguelike_travel_reaches_the_stairs_on_the_scenario_seed :: proc(t: ^testing.T) {
	// Given a floor from the default scenario seed
	world: Roguelike_World
	roguelike_world_init(&world, ROGUELIKE_DEFAULT_SEED, context.allocator)
	defer roguelike_world_destroy(&world)

	// When the player travels toward the stairs one turn at a time
	turns := 0
	for _ in 0 ..< 200 {
		if world.state != .Playing {
			break
		}
		_ = roguelike_world_travel_step(&world)
		turns += 1
	}

	// Then the run is won
	testing.expectf(
		t,
		world.state == .Won,
		"the travel run must reach the stairs, state %v after %d turns",
		world.state,
		turns,
	)
	fmt.printfln("roguelike travel: %d turns, %d hp", turns, world.player.hp)
}

@(test)
roguelike_turn_stays_under_budget :: proc(t: ^testing.T) {
	// Given a generated floor and a player who can survive many turns
	world: Roguelike_World
	roguelike_world_init(&world, ROGUELIKE_DEFAULT_SEED, context.allocator)
	defer roguelike_world_destroy(&world)
	world.player.hp = 10000
	world.player.max_hp = 10000
	turn_count := 120

	// When one hundred and twenty turns run
	start := time.tick_now()
	ran := 0
	for _ in 0 ..< turn_count {
		if world.state != .Playing {
			break
		}
		_ = roguelike_world_player_wait(&world)
		ran += 1
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(max(ran, 1))

	// Then one turn stays under the 8 ms roguelike budget
	fmt.printfln(
		"roguelike turn: %.4f ms over %d turns, %d fov rays",
		average_ms,
		ran,
		world.fov_rays,
	)
	testing.expectf(t, average_ms < 8.0, "roguelike turn: %.4f ms", average_ms)
}

@(private)
_roguelike_test_fill_floor :: proc(world: ^Roguelike_World, tile: Roguelike_Tile) {
	for row in 0 ..< ROGUELIKE_MAP_HEIGHT {
		for col in 0 ..< ROGUELIKE_MAP_WIDTH {
			roguelike_world_set_tile(world, {col, row}, tile)
		}
	}
}

@(private)
_roguelike_test_tile_distance :: proc(a, b: engine.Tile_Position) -> int {
	return abs(a.x - b.x) + abs(a.y - b.y)
}

@(private)
_roguelike_test_save_as_v1 :: proc(save: Roguelike_Save) -> Roguelike_Save_V1 {
	return {
		terrain = save.terrain,
		explored = save.explored,
		visible = save.visible,
		player = save.player,
		monsters = save.monsters,
		monster_count = save.monster_count,
		item = save.item,
		inventory = save.inventory,
		inventory_count = save.inventory_count,
		stairs = save.stairs,
		turn = save.turn,
		state = save.state,
	}
}
