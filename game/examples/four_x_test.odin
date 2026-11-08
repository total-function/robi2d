#+build !js
package game

import "../../engine"
import "core:testing"

// Four_X_World_V1 is the version 1 save shape. It lacks the last_event field
// that version 2 adds.
Four_X_World_V1 :: struct {
	terrain:    [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]Four_X_Terrain,
	explored:   [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]bool,
	visible:    [FOUR_X_MAP_HEIGHT][FOUR_X_MAP_WIDTH]bool,
	cities:     [FOUR_X_MAX_CITIES]Four_X_City,
	city_count: int,
	units:      [FOUR_X_MAX_UNITS]Four_X_Unit,
	unit_count: int,
	turn:       int,
}

// _four_x_test_world_as_v1 copies the shared fields into the version 1 shape.
@(private)
_four_x_test_world_as_v1 :: proc(world: ^Four_X_World) -> Four_X_World_V1 {
	return {
		terrain = world.terrain,
		explored = world.explored,
		visible = world.visible,
		cities = world.cities,
		city_count = world.city_count,
		units = world.units,
		unit_count = world.unit_count,
		turn = world.turn,
	}
}

@(test)
four_x_v1_save_migrates_to_v2_with_default_event :: proc(t: ^testing.T) {
	// Given a world after three turns, encoded in the version 1 shape
	world: Four_X_World
	four_x_world_init(&world)
	for _ in 0 ..< 3 {
		four_x_end_turn(&world)
	}
	v1 := _four_x_test_world_as_v1(&world)

	bytes, encode_error := engine.save_encode(v1, 1)
	testing.expect(t, engine.save_error_ok(encode_error), "the v1 world must encode")
	defer delete(bytes)

	// When the bytes load at version 2 and the migration runs
	loaded: Four_X_World
	version, decode_error := engine.save_decode(bytes, &loaded, FOUR_X_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(decode_error), "the v1 world must decode at v2")
	testing.expect_value(t, version, u32(1))
	four_x_world_migrate(&loaded, version)

	// Then the new field holds the version 1 default and the old state is kept
	testing.expect_value(t, loaded.last_event, Four_X_Event.None)
	testing.expect_value(t, loaded.turn, world.turn)
	testing.expect_value(t, loaded.terrain, world.terrain)
	testing.expect_value(t, loaded.explored, world.explored)
	testing.expect_value(t, loaded.visible, world.visible)
	testing.expect_value(t, loaded.cities, world.cities)
	testing.expect_value(t, loaded.units, world.units)
	testing.expect_value(t, loaded.city_count, world.city_count)
	testing.expect_value(t, loaded.unit_count, world.unit_count)
}

@(test)
four_x_v2_save_round_trips_last_event :: proc(t: ^testing.T) {
	// Given a world that has ended two turns
	world: Four_X_World
	four_x_world_init(&world)
	four_x_end_turn(&world)
	four_x_end_turn(&world)
	testing.expect_value(t, world.last_event, Four_X_Event.Turn_Ended)

	// When the world is encoded and decoded at version 2
	bytes, encode_error := engine.save_encode(world, FOUR_X_SAVE_VERSION)
	testing.expect(t, engine.save_error_ok(encode_error), "the world must encode")
	defer delete(bytes)

	loaded: Four_X_World
	version, decode_error := engine.save_decode(bytes, &loaded, FOUR_X_SAVE_VERSION)

	// Then the new field and the rest of the world round-trip
	testing.expect(t, engine.save_error_ok(decode_error), "the world must decode")
	testing.expect_value(t, version, u32(FOUR_X_SAVE_VERSION))
	testing.expect_value(t, loaded.last_event, Four_X_Event.Turn_Ended)
	testing.expect_value(t, loaded, world)
}
