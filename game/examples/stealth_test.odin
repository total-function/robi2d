#+build !js
package game

import "../../engine"
import "core:fmt"
import "core:testing"
import "core:time"

@(test)
stealth_wall_blocks_guard_vision :: proc(t: ^testing.T) {
	// Given a guard, a player, and a wall between them
	world: Stealth_World
	stealth_world_init(&world, context.allocator)
	defer stealth_world_destroy(&world)
	_stealth_test_fill_floor(&world)
	world.guard_count = 1
	world.guards[0] = {
		position = stealth_world_tile_center({5, 5}),
		facing   = 0,
	}
	world.player_position = stealth_world_tile_center({9, 5})
	world.state = .Playing
	stealth_world_set_tile(&world, {7, 5}, .Wall)

	// When the guard looks through the wall
	visible := stealth_world_guard_can_see(&world, 0, world.player_position)

	// Then the wall hides the player
	testing.expect(t, !visible, "the wall must block the guard vision")

	// When the wall opens
	stealth_world_set_tile(&world, {7, 5}, .Floor)
	visible = stealth_world_guard_can_see(&world, 0, world.player_position)

	// Then the guard sees the player
	testing.expect(t, visible, "the open line must show the player")
}

@(test)
stealth_guard_sees_player_and_raises_alert :: proc(t: ^testing.T) {
	// Given a guard in the open with the player in its cone
	world: Stealth_World
	stealth_world_init(&world, context.allocator)
	defer stealth_world_destroy(&world)
	_stealth_test_fill_floor(&world)
	world.guard_count = 1
	world.guards[0] = {
		position = stealth_world_tile_center({5, 5}),
		facing   = 0,
	}
	world.player_position = stealth_world_tile_center({8, 5})
	world.state = .Playing
	world.alert = .Hidden

	// When one fixed step runs
	stealth_world_step(&world, {}, 1.0 / 60.0)

	// Then the guard and the room are alerted
	testing.expect(t, world.guards[0].alerted, "the guard must see the player in the open")
	testing.expect_value(t, world.alert, Stealth_Alert_State.Alert)
	testing.expect(t, world.vision_rays > 0, "the guard must cast a vision ray")
}

@(test)
stealth_player_reaches_exit_in_fixed_step_run :: proc(t: ^testing.T) {
	// Given the default room and a route below both vision cones
	world: Stealth_World
	stealth_world_init(&world, context.allocator)
	defer stealth_world_destroy(&world)
	waypoints := [3]engine.Vec2 {
		stealth_world_tile_center({3, 14}),
		stealth_world_tile_center({27, 14}),
		stealth_world_tile_center({27, 8}),
	}
	waypoint_index := 0
	steps := 0

	// When the player walks the route at the fixed step
	for _ in 0 ..< 1200 {
		if world.state != .Playing {
			break
		}
		if waypoint_index < len(waypoints) {
			delta := waypoints[waypoint_index] - world.player_position
			if engine.vec_length(delta) <= 3 {
				waypoint_index += 1
				continue
			}
			stealth_world_step(&world, engine.vec_normalize(delta), 1.0 / 60.0)
		} else {
			stealth_world_step(&world, {}, 1.0 / 60.0)
		}
		steps += 1
	}

	// Then the run is won without an alert
	testing.expectf(
		t,
		world.state == .Won,
		"the route must reach the exit, state %v after %d steps",
		world.state,
		steps,
	)
	testing.expect_value(t, world.alert, Stealth_Alert_State.Hidden)
	fmt.printfln("stealth route: %d steps, %.2f s", steps, world.elapsed)
}

@(test)
stealth_light_falls_back_without_render_target_or_shader :: proc(t: ^testing.T) {
	// Given a post-process that cannot create a render target
	post_process: engine.Post_Process
	defer engine.post_process_destroy(&post_process)

	// When init runs with a zero size
	ready := engine.post_process_init(&post_process, 0, 0, context.allocator)

	// When the scene uses the failed post-process
	engine.post_process_begin(&post_process, engine.COLOR_BLACK)
	engine.post_process_end(&post_process)
	engine.post_process_draw(&post_process)

	// Then the scene selects the shape vignette, and a failed shader does too
	testing.expect(t, !ready, "a zero size must not create render targets")
	testing.expect_value(
		t,
		_stealth_scene_light_mode(ready, false),
		Stealth_Light_Mode.Shape_Vignette,
	)
	testing.expect_value(
		t,
		_stealth_scene_light_mode(true, false),
		Stealth_Light_Mode.Shape_Vignette,
	)
	testing.expect_value(t, _stealth_scene_light_mode(true, true), Stealth_Light_Mode.Shader)
}

@(test)
stealth_fixed_step_stays_under_budget :: proc(t: ^testing.T) {
	// Given the default room with both guards live
	world: Stealth_World
	stealth_world_init(&world, context.allocator)
	defer stealth_world_destroy(&world)
	step_count := 600

	// When the player pushes east through the room's alert zone
	start := time.tick_now()
	for _ in 0 ..< step_count {
		if world.state != .Playing {
			stealth_world_reset(&world)
		}
		stealth_world_step(&world, {1, 0}, 1.0 / 60.0)
	}
	elapsed := time.duration_seconds(time.tick_diff(start, time.tick_now()))
	average_ms := elapsed * 1000 / f64(step_count)

	// Then one step stays under the 4 ms stealth budget
	fmt.printfln(
		"stealth step: %.4f ms over %d steps, %d vision rays on the last step",
		average_ms,
		step_count,
		world.vision_rays,
	)
	testing.expectf(t, average_ms < 4.0, "stealth step: %.4f ms", average_ms)
}

@(private)
_stealth_test_fill_floor :: proc(world: ^Stealth_World) {
	for row in 0 ..< STEALTH_MAP_HEIGHT {
		for column in 0 ..< STEALTH_MAP_WIDTH {
			stealth_world_set_tile(world, {column, row}, .Floor)
		}
	}
}
