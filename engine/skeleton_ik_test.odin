#+build !js
package engine

import "core:testing"

@(private)
_SKELETON_IK_TEST_BONES ::
	`{"name":"root","parent":-1,"offset":[0,0],"rotation":0,"scale":[1,1],"length":0},` +
	`{"name":"upper","parent":0,"offset":[0,0],"rotation":0,"scale":[1,1],"length":3},` +
	`{"name":"lower","parent":1,"offset":[0,3],"rotation":0,"scale":[1,1],"length":3}`

@(private)
_SKELETON_IK_TEST_ROTATED_BONES ::
	`{"name":"root","parent":-1,"offset":[0,0],"rotation":90,"scale":[1,1],"length":0},` +
	`{"name":"upper","parent":0,"offset":[0,0],"rotation":0,"scale":[1,1],"length":3},` +
	`{"name":"lower","parent":1,"offset":[0,3],"rotation":0,"scale":[1,1],"length":3}`

// _skeleton_ik_test_document builds the two-bone chain from a bone list.
@(private)
_skeleton_ik_test_document :: proc(bones: string) -> string {
	return _skeleton_test_document(bones, "", _SKELETON_TEST_EMPTY_ANIMATION)
}

// _skeleton_ik_test_tip returns the world position of the lower bone tip.
@(private)
_skeleton_ik_test_tip :: proc(skeleton: ^Skeleton, lower_bone: int) -> Vec2 {
	position, rotation, scale := skeleton_bone_world_transform(skeleton, lower_bone)
	length := skeleton.bones[lower_bone].length * abs(scale.y)
	return position + vec_rotate({0, length}, rotation)
}

@(test)
skeleton_ik_two_bone_reaches_target :: proc(t: ^testing.T) {
	// Given a two-bone chain with three pixel segments
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)

	// When the lower tip aims at a reachable target
	solved := skeleton_ik_two_bone(&skeleton, 1, 2, {3, 3})

	// Then the tip lands on the target
	testing.expect(t, solved, "the target is reachable")
	_skeleton_test_expect_vec_near(t, "tip", _skeleton_ik_test_tip(&skeleton, 2), {3, 3})
}

@(test)
skeleton_ik_two_bone_clamps_far_target :: proc(t: ^testing.T) {
	// Given a two-bone chain with six pixels of reach
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)

	// When the target is far beyond the reach
	solved := skeleton_ik_two_bone(&skeleton, 1, 2, {100, 0})

	// Then the chain stretches toward it and stops at full reach
	testing.expect(t, solved, "a far target clamps instead of failing")
	_skeleton_test_expect_vec_near(t, "tip", _skeleton_ik_test_tip(&skeleton, 2), {6, 0})
}

@(test)
skeleton_ik_two_bone_respects_parent_rotation :: proc(t: ^testing.T) {
	// Given a chain whose root bone is turned 90 degrees
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_ROTATED_BONES))
	defer skeleton_destroy(&skeleton)

	// When the lower tip aims at a target in skeleton space
	solved := skeleton_ik_two_bone(&skeleton, 1, 2, {3, 3})

	// Then the tip lands on the target in world space
	testing.expect(t, solved, "the target is reachable")
	_skeleton_test_expect_vec_near(t, "tip", _skeleton_ik_test_tip(&skeleton, 2), {3, 3})
}

@(test)
skeleton_ik_two_bone_bend_sign_mirrors_elbow :: proc(t: ^testing.T) {
	// Given a chain and a target that needs a bent elbow
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)

	// When the solver runs with each bend sign
	skeleton_ik_two_bone(&skeleton, 1, 2, {0, 3}, 1)
	positive_elbow, _, _ := skeleton_bone_world_transform(&skeleton, 2)
	skeleton_ik_two_bone(&skeleton, 1, 2, {0, 3}, -1)
	negative_elbow, _, _ := skeleton_bone_world_transform(&skeleton, 2)

	// Then the elbow moves to the other side of the target line
	testing.expectf(t, positive_elbow.x > 0, "positive bend x: %.3f", positive_elbow.x)
	testing.expectf(t, negative_elbow.x < 0, "negative bend x: %.3f", negative_elbow.x)
}

@(test)
skeleton_ik_two_bone_rejects_broken_chain :: proc(t: ^testing.T) {
	// Given a loaded chain
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)

	// When the bones are not parent and child, or an index is out of range
	// Then the solver fails and changes nothing
	testing.expect(t, !skeleton_ik_two_bone(&skeleton, 1, 0, {3, 3}))
	testing.expect(t, !skeleton_ik_two_bone(&skeleton, 99, 2, {3, 3}))
	testing.expect(t, !skeleton_ik_two_bone(&skeleton, 1, 2, {}))
}

@(test)
skeleton_ik_two_bone_zero_weight_keeps_pose :: proc(t: ^testing.T) {
	// Given a loaded chain
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)
	before := _skeleton_ik_test_tip(&skeleton, 2)

	// When the weight is zero
	solved := skeleton_ik_two_bone(&skeleton, 1, 2, {3, 3}, weight = 0)

	// Then the solve reports true and the pose does not move
	testing.expect(t, solved, "a zero weight is a valid no-op")
	_skeleton_test_expect_vec_near(t, "tip", _skeleton_ik_test_tip(&skeleton, 2), before)
}

@(test)
skeleton_ik_two_bone_weight_blends_the_pose :: proc(t: ^testing.T) {
	// Given a chain whose tip starts six pixels below the origin
	skeleton := _skeleton_test_load(t, _skeleton_ik_test_document(_SKELETON_IK_TEST_BONES))
	defer skeleton_destroy(&skeleton)
	start := _skeleton_ik_test_tip(&skeleton, 2)

	// When the solver runs at half weight
	solved := skeleton_ik_two_bone(&skeleton, 1, 2, {3, 3}, weight = 0.5)

	// Then the tip moves part of the way but does not reach the target
	testing.expect(t, solved, "the target is reachable")
	tip := _skeleton_ik_test_tip(&skeleton, 2)
	testing.expectf(t, vec_distance(tip, start) > 0.1, "tip did not move: %v", tip)
	testing.expectf(t, vec_distance(tip, {3, 3}) > 0.1, "half weight reached the target: %v", tip)
}
