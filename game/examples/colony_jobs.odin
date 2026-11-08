package game

import "../../engine"

// Colony slice constants. The world is a fixed array, so one step allocates
// nothing.
COLONY_COLONIST_COUNT :: 8
COLONY_MAP_WIDTH :: 24
COLONY_MAP_HEIGHT :: 16
COLONY_TILE_SIZE :: 32
COLONY_WORLD_WIDTH :: COLONY_MAP_WIDTH * COLONY_TILE_SIZE
COLONY_WORLD_HEIGHT :: COLONY_MAP_HEIGHT * COLONY_TILE_SIZE
COLONY_DAY_SECONDS :: 60
COLONY_WALK_SPEED :: 110
COLONY_FARM_WORK :: 3.0
COLONY_BUILD_WORK :: 3.0
COLONY_BUILD_REQUIRED :: 3
COLONY_START_FOOD :: 14
COLONY_MAX_FOOD :: 60
COLONY_RAID_TIME :: 0.62
COLONY_RAID_STEAL :: 4
COLONY_RAID_SPEED :: 75
COLONY_TARGET_SPACING :: 18
COLONY_SEPARATION :: 17
COLONY_SAVE_VERSION :: 1
COLONY_SAVE_FILE :: "colony.json"

// Colony_Tile is one square on the colony map.
Colony_Tile :: enum {
	Grass,
	Field,
	Stockpile,
	Build_Site,
	Bed,
	Hut,
}

// Colony_Job is what a colonist is doing.
Colony_Job :: enum {
	Idle,
	Haul,
	Build,
	Farm,
	Rest,
}

// Colony_Need names one of the three needs.
Colony_Need :: enum {
	Food,
	Rest,
	Mood,
}

// Colony_Name is the name tag on one colonist.
Colony_Name :: enum {
	Ada,
	Ben,
	Cleo,
	Dev,
	Eve,
	Finn,
	Gus,
	Hana,
}

// Colony_Colonist holds one settler. Needs are in the range 0 to 1.
Colony_Colonist :: struct {
	name:     Colony_Name,
	position: engine.Vec2,
	food:     f32,
	rest:     f32,
	mood:     f32,
	job:      Colony_Job,
	target:   engine.Tile_Position,
	has_item: bool,
	work:     f32,
	alive:    bool,
}

// Colony_World is the whole colony state outside rendering and input. Every
// field is a value, so a save round trip needs no cleanup.
Colony_World :: struct {
	tiles:           [COLONY_MAP_HEIGHT][COLONY_MAP_WIDTH]Colony_Tile,
	colonists:       [COLONY_COLONIST_COUNT]Colony_Colonist,
	food:            int,
	wood:            int,
	loose_wood:      int,
	wood_claimed:    int,
	build_progress:  int,
	build_claimed:   int,
	build_complete:  bool,
	day:             int,
	day_time:        f32,
	elapsed:         f32,
	raid_active:     bool,
	raid_done:       bool,
	raid_position:   engine.Vec2,
	starving:        int,
	completed_haul:  int,
	completed_build: int,
	completed_farm:  int,
	completed_rest:  int,
}

// colony_world_init clears the map and places the starting colony. The map has
// three fields, a stockpile, a build site, a wood pile, and eight beds.
colony_world_init :: proc(world: ^Colony_World) {
	world^ = {}
	world.day = 1
	world.food = COLONY_START_FOOD
	world.loose_wood = 4

	for row in 0 ..< COLONY_MAP_HEIGHT {
		for col in 0 ..< COLONY_MAP_WIDTH {
			world.tiles[row][col] = .Grass
		}
	}
	for index in 0 ..< 3 {
		world.tiles[5][3 + index * 2] = .Field
	}
	world.tiles[7][9] = .Stockpile
	world.tiles[7][14] = .Build_Site
	for index in 0 ..< COLONY_COLONIST_COUNT {
		world.tiles[4 + index][19] = .Bed
	}

	for index in 0 ..< COLONY_COLONIST_COUNT {
		world.colonists[index] = {
			name     = Colony_Name(index),
			position = colony_tile_center({11 + index % 4, 11 + index / 4}),
			food     = 0.80,
			rest     = 0.85,
			mood     = 0.70,
			job      = .Idle,
			alive    = true,
		}
	}
}

// colony_colonist_name returns the display name for a name tag.
colony_colonist_name :: proc(name: Colony_Name) -> string {
	switch name {
	case .Ada:
		return "Ada"
	case .Ben:
		return "Ben"
	case .Cleo:
		return "Cleo"
	case .Dev:
		return "Dev"
	case .Eve:
		return "Eve"
	case .Finn:
		return "Finn"
	case .Gus:
		return "Gus"
	case .Hana:
		return "Hana"
	}
	return "Colonist"
}

// colony_reset restores the starting colony. The scene uses it for the reset
// button, and a test uses it after a saved run.
colony_reset :: proc(world: ^Colony_World) {
	colony_world_init(world)
}

// colony_tile_center returns the world center of one map tile. Tile positions
// use x as the column and y as the row.
colony_tile_center :: proc(tile: engine.Tile_Position) -> engine.Vec2 {
	return {
		f32(tile.x) * COLONY_TILE_SIZE + COLONY_TILE_SIZE / 2,
		f32(tile.y) * COLONY_TILE_SIZE + COLONY_TILE_SIZE / 2,
	}
}

// colony_tile_in_bounds reports whether a tile is on the map.
colony_tile_in_bounds :: proc(tile: engine.Tile_Position) -> bool {
	return tile.x >= 0 && tile.x < COLONY_MAP_WIDTH && tile.y >= 0 && tile.y < COLONY_MAP_HEIGHT
}

// colony_is_night reports whether the day clock is in the night part.
colony_is_night :: proc(world: ^Colony_World) -> bool {
	return world.day_time >= 0.65
}

// colony_field_tile returns the field a colonist prefers. The index spreads the
// eight colonists over the three fields.
colony_field_tile :: proc(index: int) -> engine.Tile_Position {
	return {3 + (index % 3) * 2, 5}
}

// colony_bed_tile returns the bed for one colonist.
colony_bed_tile :: proc(index: int) -> engine.Tile_Position {
	return {19, 4 + index % COLONY_COLONIST_COUNT}
}

// colony_wood_tile returns the loose wood pile.
colony_wood_tile :: proc() -> engine.Tile_Position {
	return {20, 7}
}

// colony_stockpile_tile returns the stockpile tile.
colony_stockpile_tile :: proc() -> engine.Tile_Position {
	return {9, 7}
}

// colony_build_tile returns the build site tile.
colony_build_tile :: proc() -> engine.Tile_Position {
	return {14, 7}
}

// colony_shared_target_position returns a distinct standing spot around a tile
// that several colonists use. The eight offsets keep a group from stacking.
colony_shared_target_position :: proc(index: int, tile: engine.Tile_Position) -> engine.Vec2 {
	offsets := [COLONY_COLONIST_COUNT]engine.Vec2 {
		{-COLONY_TARGET_SPACING, -COLONY_TARGET_SPACING},
		{0, -COLONY_TARGET_SPACING},
		{COLONY_TARGET_SPACING, -COLONY_TARGET_SPACING},
		{-COLONY_TARGET_SPACING, 0},
		{COLONY_TARGET_SPACING, 0},
		{-COLONY_TARGET_SPACING, COLONY_TARGET_SPACING},
		{0, COLONY_TARGET_SPACING},
		{COLONY_TARGET_SPACING, COLONY_TARGET_SPACING},
	}
	return colony_tile_center(tile) + offsets[index % COLONY_COLONIST_COUNT]
}

// colony_clamp_position keeps a colonist inside the map after a separation
// push.
@(private)
colony_clamp_position :: proc(position: engine.Vec2) -> engine.Vec2 {
	margin := f32(COLONY_TILE_SIZE / 2)
	return {
		clamp(position.x, margin, f32(COLONY_WORLD_WIDTH) - margin),
		clamp(position.y, margin, f32(COLONY_WORLD_HEIGHT) - margin),
	}
}

// colony_separate_colonists pushes overlapping colonists apart. It runs after
// jobs, so a group that walks the same route does not share one spot.
@(private)
colony_separate_colonists :: proc(world: ^Colony_World) {
	minimum := f32(COLONY_SEPARATION)
	for _ in 0 ..< 2 {
		for index_a in 0 ..< COLONY_COLONIST_COUNT {
			a := &world.colonists[index_a]
			if !a.alive {
				continue
			}
			for index_b in index_a + 1 ..< COLONY_COLONIST_COUNT {
				b := &world.colonists[index_b]
				if !b.alive {
					continue
				}
				delta := b.position - a.position
				distance_squared := engine.vec_length_squared(delta)
				if distance_squared >= minimum * minimum {
					continue
				}
				direction: engine.Vec2
				distance := engine.vec_length(delta)
				if distance > 0.001 {
					direction = delta / distance
				} else {
					fallback := engine.Vec2{f32(index_a % 3) - 1, f32(index_b % 3) - 1}
					if engine.vec_length_squared(fallback) < 0.1 {
						fallback = {1, 0}
					}
					direction = engine.vec_normalize(fallback)
					distance = 0
				}
				push := direction * ((minimum - distance) / 2)
				a.position = colony_clamp_position(a.position - push)
				b.position = colony_clamp_position(b.position + push)
			}
		}
	}
}

// colony_alive_count returns how many colonists are alive.
colony_alive_count :: proc(world: ^Colony_World) -> int {
	count := 0
	for colonist in world.colonists {
		if colonist.alive {
			count += 1
		}
	}
	return count
}

// colony_job_count returns how many colonists hold one job.
colony_job_count :: proc(world: ^Colony_World, job: Colony_Job) -> int {
	count := 0
	for colonist in world.colonists {
		if colonist.alive && colonist.job == job {
			count += 1
		}
	}
	return count
}

// colony_completed_total returns the total number of finished jobs.
colony_completed_total :: proc(world: ^Colony_World) -> int {
	return(
		world.completed_haul +
		world.completed_build +
		world.completed_farm +
		world.completed_rest \
	)
}

// colony_average_need returns the average of one need across the living
// colonists. It returns 0 when nobody is alive.
colony_average_need :: proc(world: ^Colony_World, need: Colony_Need) -> f32 {
	total: f32
	count := 0
	for colonist in world.colonists {
		if !colonist.alive {
			continue
		}
		switch need {
		case .Food:
			total += colonist.food
		case .Rest:
			total += colonist.rest
		case .Mood:
			total += colonist.mood
		}
		count += 1
	}
	if count == 0 {
		return 0
	}
	return total / f32(count)
}

// colony_start_job sets one colonist's job and target.
@(private)
colony_start_job :: proc(
	colonist: ^Colony_Colonist,
	job: Colony_Job,
	target: engine.Tile_Position,
) {
	colonist.job = job
	colonist.target = target
	colonist.work = 0
}

// colony_choose_job picks the next job for an idle colonist. Urgent rest comes
// first, then hauling, building, night rest, and farming.
colony_choose_job :: proc(world: ^Colony_World, index: int) {
	colonist := &world.colonists[index]
	if !colonist.alive || colonist.job != .Idle {
		return
	}

	if colonist.rest <= 0.25 {
		colony_start_job(colonist, .Rest, colony_bed_tile(index))
		return
	}

	if world.loose_wood - world.wood_claimed > 0 {
		world.wood_claimed += 1
		colony_start_job(colonist, .Haul, colony_wood_tile())
		return
	}

	if !world.build_complete && world.wood - world.build_claimed > 0 {
		world.build_claimed += 1
		colony_start_job(colonist, .Build, colony_build_tile())
		return
	}

	if colony_is_night(world) && colonist.rest < 0.95 {
		colony_start_job(colonist, .Rest, colony_bed_tile(index))
		return
	}

	if world.food < COLONY_MAX_FOOD {
		colony_start_job(colonist, .Farm, colony_field_tile(index))
		return
	}

	if colonist.rest < 0.95 {
		colony_start_job(colonist, .Rest, colony_bed_tile(index))
		return
	}

	colonist.job = .Idle
}

// colony_move_toward moves one colonist toward a world point. It returns true
// when the colonist arrived this step.
colony_move_toward :: proc(
	colonist: ^Colony_Colonist,
	target: engine.Vec2,
	delta_time: f32,
) -> bool {
	delta := target - colonist.position
	distance := engine.vec_length(delta)
	step := COLONY_WALK_SPEED * delta_time
	if distance <= step {
		colonist.position = target
		return true
	}
	if distance <= 0.001 {
		return true
	}
	colonist.position += delta / distance * step
	return false
}

// colony_update_needs drains food and rest, eats from the stockpile, and moves
// mood with the other needs.
colony_update_needs :: proc(world: ^Colony_World, delta_time: f32) {
	for index in 0 ..< COLONY_COLONIST_COUNT {
		colonist := &world.colonists[index]
		if !colonist.alive {
			continue
		}

		colonist.food = max(colonist.food - delta_time * 0.012, 0)
		if colonist.job != .Rest {
			colonist.rest = max(colonist.rest - delta_time * 0.006, 0)
		}

		if colonist.food <= 0.5 && world.food > 0 {
			world.food -= 1
			colonist.food = min(colonist.food + 0.45, 1)
		}

		if colonist.food < 0.2 || colonist.rest < 0.2 {
			colonist.mood = max(colonist.mood - delta_time * 0.04, 0)
		} else {
			colonist.mood = min(colonist.mood + delta_time * 0.004, 1)
		}
	}

	world.starving = 0
	for colonist in world.colonists {
		if colonist.alive && colonist.food <= 0 {
			world.starving += 1
		}
	}
}

// colony_update_raid moves the one raider to the stockpile, steals food, and
// leaves. The raid starts once per run.
colony_update_raid :: proc(world: ^Colony_World, delta_time: f32) {
	if !world.raid_done && !world.raid_active && world.day_time >= COLONY_RAID_TIME {
		world.raid_active = true
		world.raid_position = colony_tile_center({22, 7})
	}
	if !world.raid_active {
		return
	}

	target := colony_tile_center(colony_stockpile_tile())
	delta := target - world.raid_position
	distance := engine.vec_length(delta)
	step := COLONY_RAID_SPEED * delta_time
	if distance <= step {
		world.raid_position = target
		stolen := min(world.food, COLONY_RAID_STEAL)
		world.food -= stolen
		for index in 0 ..< COLONY_COLONIST_COUNT {
			world.colonists[index].mood = max(world.colonists[index].mood - 0.15, 0)
		}
		world.raid_active = false
		world.raid_done = true
		return
	}
	if distance > 0.001 {
		world.raid_position += delta / distance * step
	}
}

// colony_update_job advances one colonist's job. Every branch ends at a job
// that a headless test can count.
colony_update_job :: proc(world: ^Colony_World, index: int, delta_time: f32) {
	colonist := &world.colonists[index]
	switch colonist.job {
	case .Idle:
		return
	case .Haul:
		if !colonist.has_item {
			if !colony_move_toward(
				colonist,
				colony_shared_target_position(index, colony_wood_tile()),
				delta_time,
			) {
				return
			}
			if world.loose_wood > 0 {
				world.loose_wood -= 1
				if world.wood_claimed > 0 {
					world.wood_claimed -= 1
				}
				colonist.has_item = true
				colonist.target = colony_stockpile_tile()
				return
			}
			colonist.job = .Idle
			return
		}

		if !colony_move_toward(
			colonist,
			colony_shared_target_position(index, colony_stockpile_tile()),
			delta_time,
		) {
			return
		}
		world.wood += 1
		colonist.has_item = false
		world.completed_haul += 1
		colonist.mood = min(colonist.mood + 0.05, 1)
		colonist.job = .Idle

	case .Build:
		if world.build_complete {
			if world.build_claimed > 0 {
				world.build_claimed -= 1
			}
			colonist.job = .Idle
			colonist.work = 0
			return
		}
		if !colony_move_toward(
			colonist,
			colony_shared_target_position(index, colony_build_tile()),
			delta_time,
		) {
			return
		}
		colonist.work += delta_time
		if colonist.work < COLONY_BUILD_WORK {
			return
		}
		colonist.work = 0
		if world.build_claimed > 0 {
			world.build_claimed -= 1
		}
		if world.wood > 0 {
			world.wood -= 1
			world.build_progress += 1
			world.completed_build += 1
			colonist.mood = min(colonist.mood + 0.06, 1)
		}
		if world.build_progress >= COLONY_BUILD_REQUIRED {
			world.build_complete = true
			world.tiles[7][14] = .Hut
		}
		colonist.job = .Idle

	case .Farm:
		if !colony_move_toward(
			colonist,
			colony_shared_target_position(index, colony_field_tile(index)),
			delta_time,
		) {
			return
		}
		colonist.work += delta_time
		if colonist.work < COLONY_FARM_WORK {
			return
		}
		colonist.work = 0
		if world.food < COLONY_MAX_FOOD {
			world.food += 1
		}
		world.completed_farm += 1
		colonist.mood = min(colonist.mood + 0.05, 1)
		colonist.job = .Idle

	case .Rest:
		if !colony_move_toward(colonist, colony_tile_center(colony_bed_tile(index)), delta_time) {
			return
		}
		colonist.rest = min(colonist.rest + delta_time * 0.4, 1)
		if colonist.rest >= 0.95 {
			world.completed_rest += 1
			colonist.mood = min(colonist.mood + 0.03, 1)
			colonist.job = .Idle
		}
	}
}

// colony_world_step advances the colony by one fixed step.
colony_world_step :: proc(world: ^Colony_World, delta_time: f32) {
	if delta_time <= 0 {
		return
	}
	world.elapsed += delta_time
	world.day_time += delta_time / COLONY_DAY_SECONDS
	if world.day_time >= 1 {
		world.day_time -= 1
		world.day += 1
	}

	colony_update_needs(world, delta_time)
	colony_update_raid(world, delta_time)

	for index in 0 ..< COLONY_COLONIST_COUNT {
		colonist := &world.colonists[index]
		if !colonist.alive {
			continue
		}
		if colonist.job == .Idle {
			colony_choose_job(world, index)
		}
		colony_update_job(world, index, delta_time)
	}
	colony_separate_colonists(world)
}

// colony_world_save writes the colony under the app save root.
colony_world_save :: proc(world: ^Colony_World) -> engine.Save_Error {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, COLONY_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return path_error
	}
	return engine.save_write_file(path, world^, COLONY_SAVE_VERSION)
}

// colony_world_load reads a saved colony. A failed read leaves the current
// world unchanged.
colony_world_load :: proc(world: ^Colony_World) -> (saved_version: u32, err: engine.Save_Error) {
	path, path_error := engine.save_path(EXAMPLE_APP_NAME, COLONY_SAVE_FILE)
	if !engine.save_error_ok(path_error) {
		return 0, path_error
	}
	loaded: Colony_World
	saved_version, err = engine.save_read_file(path, &loaded, COLONY_SAVE_VERSION)
	if engine.save_error_ok(err) {
		world^ = loaded
	}
	return saved_version, err
}
