#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

@(test)
rts_group_order_builds_one_flow_field :: proc(t: ^testing.T) {
	// Given every player unit selected on the starting side of the wall
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	selected := rts_world_select_box(&world, {0, 0}, {f32(RTS_WORLD_WIDTH), f32(RTS_WORLD_HEIGHT)})
	testing.expect_value(t, selected, RTS_UNITS_PER_SIDE)
	builds_before := world.flow_builds

	// When the group receives one move order on the far side of the wall
	target := engine.Vec2{f32((RTS_WALL_COLUMN + 3) * RTS_TILE_SIZE), f32(4 * RTS_TILE_SIZE)}
	assigned := rts_world_command_move(&world, target)
	testing.expect_value(t, assigned, selected)

	// Then the order built one field and every route follows it through a gap
	testing.expect_value(t, world.flow_builds, builds_before + 1)
	testing.expect_value(t, world.flow.width, RTS_MAP_WIDTH)
	testing.expect_value(t, world.flow.height, RTS_MAP_HEIGHT)
	used_gap := false
	for index in 0 ..< world.unit_count {
		unit := world.units[index]
		if unit.team != .Player || !unit.selected || unit.hp <= 0 {
			continue
		}
		testing.expectf(t, unit.path_len > 1, "unit %d must get a route", index)
		for path_index in 0 ..< unit.path_len {
			tile := unit.path[path_index]
			testing.expectf(
				t,
				rts_tile_walkable(&world.tile_map, tile),
				"unit %d path tile %v must be walkable",
				index,
				tile,
			)
			if tile.x == RTS_WALL_COLUMN &&
			   (tile.y < RTS_WAVE_GAP_ROW || tile.y >= RTS_MAP_HEIGHT - RTS_WAVE_GAP_ROW) {
				used_gap = true
			}
			if path_index + 1 < unit.path_len {
				direction, found := engine.pathfinding_flow_field_direction(world.flow, tile)
				testing.expect(t, found, "every path tile must read from the field")
				testing.expect_value(t, direction, unit.path[path_index + 1])
			}
		}
	}
	testing.expect(t, used_gap, "a group route must use a wall gap")

	// When the group moves for ten simulated seconds
	for _ in 0 ..< 600 {
		rts_world_step(&world, 1.0 / 60.0)
	}

	// Then no step rebuilt the field and the group crossed the wall on foot
	testing.expect_value(t, world.flow_builds, builds_before + 1)
	crossed := false
	for unit in world.units[:world.unit_count] {
		if unit.team != .Player || unit.hp <= 0 {
			continue
		}
		testing.expectf(
			t,
			rts_world_position_walkable(&world, unit.position),
			"unit at %v must stay on ground",
			unit.position,
		)
		if unit.position.x > f32(RTS_WALL_COLUMN * RTS_TILE_SIZE) {
			crossed = true
		}
	}
	testing.expect(t, crossed, "the group must cross the wall through a gap")
}

@(test)
rts_minimap_markers_and_camera_rect :: proc(t: ^testing.T) {
	// Given a world and a minimap pixel buffer
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	minimap := engine.Minimap {
		width  = RTS_MAP_WIDTH,
		height = RTS_MAP_HEIGHT,
		pixels = make([]engine.Color, RTS_MAP_WIDTH * RTS_MAP_HEIGHT),
	}
	defer delete(minimap.pixels)

	// When the fill runs with a camera view in the open bottom-right corner
	view := engine.Rect {
		f32(20 * RTS_TILE_SIZE),
		f32(24 * RTS_TILE_SIZE),
		f32(4 * RTS_TILE_SIZE),
		f32(2 * RTS_TILE_SIZE),
	}
	rts_world_fill_minimap(&world, &minimap, view)

	// Then both team markers are still painted
	player_seen := false
	enemy_seen := false
	for pixel in minimap.pixels {
		if pixel == RTS_MINIMAP_PLAYER_COLOR {
			player_seen = true
		}
		if pixel == RTS_MINIMAP_ENEMY_COLOR {
			enemy_seen = true
		}
	}
	testing.expect(t, player_seen, "the minimap must show player units")
	testing.expect(t, enemy_seen, "the minimap must show enemy units")

	// And the camera rectangle covers the tiles under the view
	for x in 20 ..= 23 {
		testing.expect_value(t, minimap.pixels[24 * minimap.width + x], RTS_MINIMAP_CAMERA_COLOR)
		testing.expect_value(t, minimap.pixels[25 * minimap.width + x], RTS_MINIMAP_CAMERA_COLOR)
	}
	for y in 24 ..= 25 {
		testing.expect_value(t, minimap.pixels[y * minimap.width + 20], RTS_MINIMAP_CAMERA_COLOR)
		testing.expect_value(t, minimap.pixels[y * minimap.width + 23], RTS_MINIMAP_CAMERA_COLOR)
	}

	// And the first player unit keeps its own marker pixel
	unit := world.units[0]
	tile := rts_world_tile_at(&world, unit.position)
	pixel, inside := engine.minimap_tile_to_texture(minimap, tile)
	testing.expect(t, inside, "the unit tile must be on the minimap")
	testing.expect_value(
		t,
		minimap.pixels[pixel.y * minimap.width + pixel.x],
		RTS_MINIMAP_PLAYER_COLOR,
	)
}

@(test)
rts_flow_field_build_cost_is_under_budget :: proc(t: ^testing.T) {
	// Given a world and a goal on the far side of the wall
	world: Rts_World
	rts_world_init(&world, context.allocator)
	defer rts_world_destroy(&world)
	goals := [1]engine.Tile_Position{{RTS_MAP_WIDTH - 4, RTS_MAP_HEIGHT / 2}}
	rebuilds := 40

	// When the group field is rebuilt forty times
	start := time.tick_now()
	for _ in 0 ..< rebuilds {
		rts_world_rebuild_flow(&world, goals[:])
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(rebuilds)

	// Then one rebuild stays under the 4 ms RTS budget
	fmt.printfln("rts flow field build: %.4f ms", average_ms)
	testing.expectf(t, average_ms < 4.0, "rts flow field build: %.4f ms", average_ms)
}
