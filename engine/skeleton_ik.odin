package engine

import "core:math"

// skeleton_ik_two_bone aims a two-bone chain at a target in skeleton space.
// upper_bone is the first bone and lower_bone is its child. The solver measures
// the first segment from the upper bone origin to the lower bone origin, and the
// second segment along the lower bone local +y by its length. It writes both
// local rotations, rebuilds the pose, and returns true when it solved.
//
// The target uses the same space as skeleton_draw's position offset. To aim at a
// world point, subtract the draw position from it first.
//
// bend_sign picks the elbow side: a negative value bends the other way. A target
// that is out of reach clamps to the chain reach. A target at the upper bone
// origin, an invalid bone index, a broken parent link, or a zero segment length
// returns false and leaves the pose unchanged.
//
// weight blends from the current clip pose (0) to the solved pose (1). Call the
// solver after skeleton_update and before skeleton_draw. The next
// skeleton_update samples the active clip again and replaces the IK rotations.
skeleton_ik_two_bone :: proc(
	skeleton: ^Skeleton,
	upper_bone: int,
	lower_bone: int,
	target: Vec2,
	bend_sign: f32 = 1,
	weight: f32 = 1,
) -> bool {
	if upper_bone < 0 ||
	   upper_bone >= len(skeleton.bones) ||
	   lower_bone < 0 ||
	   lower_bone >= len(skeleton.bones) {
		return false
	}
	if skeleton.bones[lower_bone].parent != upper_bone {
		return false
	}
	if len(skeleton.pose_local) != len(skeleton.bones) ||
	   len(skeleton.pose_world) != len(skeleton.bones) {
		return false
	}
	if weight <= 0 {
		return true
	}
	if math.is_nan(target.x) ||
	   math.is_nan(target.y) ||
	   math.is_inf(target.x) ||
	   math.is_inf(target.y) {
		return false
	}

	upper_transform := skeleton.pose_world[upper_bone]
	lower_transform := skeleton.pose_world[lower_bone]
	offset := skeleton.bones[lower_bone].offset * upper_transform.scale
	upper_length := vec_length(offset)
	lower_length := skeleton.bones[lower_bone].length * abs(lower_transform.scale.y)
	if upper_length <= 0 || lower_length <= 0 {
		return false
	}

	root := upper_transform.position
	to_target := target - root
	distance := vec_length(to_target)
	if distance <= 0 {
		return false
	}
	direction := to_target / distance
	minimum_reach := abs(upper_length - lower_length)
	if minimum_reach < 1e-6 {
		minimum_reach = 1e-6
	}
	distance = clamp(distance, minimum_reach, upper_length + lower_length)
	solved_target := root + direction * distance

	// Law of cosines: the angle between the upper segment and the line to the
	// target. The cosine is clamped so a reachable edge case cannot produce NaN.
	cosine :=
		(upper_length * upper_length + distance * distance - lower_length * lower_length) /
		(2 * upper_length * distance)
	upper_segment_angle :=
		vec_angle(direction) - (bend_sign < 0 ? -1 : 1) * math.acos_f32(clamp(cosine, -1, 1))
	elbow := root + vec_from_angle(upper_segment_angle) * upper_length
	lower_segment_angle := vec_angle(solved_target - elbow)

	// A bone points along local +y. The upper segment points along the lower
	// bone offset, which may not be +y, so remove that offset angle first.
	upper_world_rotation := upper_segment_angle - vec_angle(offset)
	lower_world_rotation := lower_segment_angle - math.PI / 2

	parent_rotation: f32 = 0
	if parent := skeleton.bones[upper_bone].parent; parent >= 0 {
		parent_rotation = skeleton.pose_world[parent].rotation
	}
	local_upper := upper_world_rotation - parent_rotation
	local_lower := lower_world_rotation - upper_world_rotation

	blend := clamp(weight, 0, 1)
	skeleton.pose_local[upper_bone].rotation +=
		_skeleton_animation_shortest_delta(
			local_upper - skeleton.pose_local[upper_bone].rotation,
		) *
		blend
	skeleton.pose_local[lower_bone].rotation +=
		_skeleton_animation_shortest_delta(
			local_lower - skeleton.pose_local[lower_bone].rotation,
		) *
		blend
	_skeleton_pose_rebuild_world(skeleton)
	return true
}
