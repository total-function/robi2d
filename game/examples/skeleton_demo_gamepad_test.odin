#+build !js
package game

import "../../engine"
import "core:testing"

@(test)
skeleton_demo_move_direction_combines_keys_and_stick :: proc(t: ^testing.T) {
	// Given keyboard-only input
	left := _skeleton_demo_scene_direction(true, false, 0)
	right := _skeleton_demo_scene_direction(false, true, 0)
	both := _skeleton_demo_scene_direction(true, true, 0)

	// Then it sets the axis or cancels when both are held
	testing.expect_value(t, left, f32(-1))
	testing.expect_value(t, right, f32(1))
	testing.expect_value(t, both, f32(0))

	// When the stick adds to the keys
	stick := _skeleton_demo_scene_direction(false, false, 0.5)
	oppose := _skeleton_demo_scene_direction(false, true, -1)
	clamp_left := _skeleton_demo_scene_direction(true, false, -1)

	// Then the result is clamped to -1 through 1
	testing.expect_value(t, stick, f32(0.5))
	testing.expect_value(t, oppose, f32(0))
	testing.expect_value(t, clamp_left, f32(-1))
}

@(test)
skeleton_demo_right_stick_aim_applies_deadzone_and_normalizes :: proc(t: ^testing.T) {
	// Given a stick inside the deadzone
	aim := _skeleton_demo_scene_right_stick_aim(0.2, -0.1)

	// Then the aim vector is zero
	testing.expect_value(t, aim, engine.Vec2{})

	// Given a diagonal stick beyond the deadzone
	aim = _skeleton_demo_scene_right_stick_aim(0.8, -0.8)

	// Then the aim vector is normalized
	testing.expectf(t, abs(engine.vec_length(aim) - 1) < 0.001, "aim length: %v", aim)
	testing.expectf(t, abs(aim.x + aim.y) < 0.001, "aim diagonal: %v", aim)

	// Given a cardinal stick
	aim = _skeleton_demo_scene_right_stick_aim(1, 0)

	// Then the aim points along the axis
	testing.expect_value(t, aim, engine.Vec2{1, 0})
}

@(test)
skeleton_demo_gamepad_aim_target_uses_distance_and_mirrors_facing :: proc(t: ^testing.T) {
	// Given a hero and a diagonal right stick aim
	hero := engine.Vec2{30, -20}
	aim := _skeleton_demo_scene_right_stick_aim(1, 1)

	// When the world target is built
	target := _skeleton_demo_scene_gamepad_aim_world_target(hero, aim)
	offset := target - hero

	// Then it sits a fixed distance from the hero along the aim
	testing.expectf(
		t,
		abs(engine.vec_length(offset) - SKELETON_DEMO_GAMEPAD_AIM_DISTANCE) < 0.001,
		"aim distance: %v",
		offset,
	)
	testing.expectf(t, abs(offset.x - offset.y) < 0.001, "aim direction: %v", offset)

	// When the hero faces right
	right_rig := _skeleton_demo_scene_rig_aim(hero, 1, target)
	testing.expect_value(t, right_rig, offset)

	// When the hero faces left
	left_rig := _skeleton_demo_scene_rig_aim(hero, -1, target)

	// Then the rig aim mirrors x
	testing.expect_value(t, left_rig.x, -offset.x)
	testing.expect_value(t, left_rig.y, offset.y)

	// When the aim vector is zero
	testing.expect_value(t, _skeleton_demo_scene_gamepad_aim_world_target(hero, {}), hero)
}

@(test)
skeleton_demo_action_prefers_reset_and_accepts_slash :: proc(t: ^testing.T) {
	// Given each combination of reset and slash presses
	none := _skeleton_demo_scene_action(false, false)
	slash := _skeleton_demo_scene_action(false, true)
	reset := _skeleton_demo_scene_action(true, false)
	both := _skeleton_demo_scene_action(true, true)

	// Then a single press selects its action and reset wins over slash
	testing.expect_value(t, none, Skeleton_Demo_Action.None)
	testing.expect_value(t, slash, Skeleton_Demo_Action.Slash)
	testing.expect_value(t, reset, Skeleton_Demo_Action.Reset)
	testing.expect_value(t, both, Skeleton_Demo_Action.Reset)
}
