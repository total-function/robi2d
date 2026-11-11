package engine

import "core:math"

// Sampling and interpolation for Skeleton_Track channels. Times are in seconds.
// Rotation values are in radians. Every helper treats a missing key list as the
// identity for that channel.

@(private)
_skeleton_animation_degrees_to_radians :: proc(degrees: f32) -> f32 {
	return degrees * math.PI / 180
}

// _skeleton_animation_shortest_delta wraps delta to `(-PI, PI]`, so a rotation
// takes the short way around the circle.
@(private)
_skeleton_animation_shortest_delta :: proc(delta: f32) -> f32 {
	turn: f32 = 2 * math.PI
	wrapped := delta - turn * math.round_f32(delta / turn)
	if wrapped <= -math.PI {
		wrapped += turn
	}
	return wrapped
}

// _skeleton_animation_rotation_segment returns the key pair around time and the
// fraction from the first key to the second.
@(private)
_skeleton_animation_rotation_segment :: proc(
	keys: []Skeleton_Rotate_Key,
	time: f32,
) -> (
	index: int,
	fraction: f32,
) {
	count := len(keys)
	if count < 2 || time <= keys[0].time {
		return 0, 0
	}
	if time >= keys[count - 1].time {
		return count - 2, 1
	}
	for key_index in 0 ..< count - 1 {
		if time <= keys[key_index + 1].time {
			span := keys[key_index + 1].time - keys[key_index].time
			if span <= 0 {
				return key_index, 0
			}
			return key_index, (time - keys[key_index].time) / span
		}
	}
	return count - 2, 1
}

// _skeleton_animation_vec2_segment returns the key pair around time and the
// fraction from the first key to the second.
@(private)
_skeleton_animation_vec2_segment :: proc(
	keys: []Skeleton_Vec2_Key,
	time: f32,
) -> (
	index: int,
	fraction: f32,
) {
	count := len(keys)
	if count < 2 || time <= keys[0].time {
		return 0, 0
	}
	if time >= keys[count - 1].time {
		return count - 2, 1
	}
	for key_index in 0 ..< count - 1 {
		if time <= keys[key_index + 1].time {
			span := keys[key_index + 1].time - keys[key_index].time
			if span <= 0 {
				return key_index, 0
			}
			return key_index, (time - keys[key_index].time) / span
		}
	}
	return count - 2, 1
}

// _skeleton_animation_sample_rotation returns the rotation at time. It holds the
// first key before the track and the last key after it, and it takes the short
// path between keys.
@(private)
_skeleton_animation_sample_rotation :: proc(keys: []Skeleton_Rotate_Key, time: f32) -> f32 {
	if len(keys) == 0 {
		return 0
	}
	if time <= keys[0].time {
		return keys[0].value
	}
	last := keys[len(keys) - 1]
	if time >= last.time {
		return last.value
	}
	key_index, fraction := _skeleton_animation_rotation_segment(keys, time)
	start := keys[key_index].value
	delta := _skeleton_animation_shortest_delta(keys[key_index + 1].value - start)
	return start + delta * fraction
}

// _skeleton_animation_sample_vec2 returns the linear interpolation at time. It
// holds the first key before the track and the last key after it. An empty key
// list returns zeros.
@(private)
_skeleton_animation_sample_vec2 :: proc(keys: []Skeleton_Vec2_Key, time: f32) -> Vec2 {
	if len(keys) == 0 {
		return {}
	}
	if time <= keys[0].time {
		return keys[0].value
	}
	last := keys[len(keys) - 1]
	if time >= last.time {
		return last.value
	}
	key_index, fraction := _skeleton_animation_vec2_segment(keys, time)
	return vec_lerp(keys[key_index].value, keys[key_index + 1].value, fraction)
}

// _skeleton_animation_sample_translate returns the translation at time. A
// missing channel adds nothing.
@(private)
_skeleton_animation_sample_translate :: proc(keys: []Skeleton_Vec2_Key, time: f32) -> Vec2 {
	return _skeleton_animation_sample_vec2(keys, time)
}

// _skeleton_animation_sample_scale returns the scale factor at time. A missing
// channel multiplies by one.
@(private)
_skeleton_animation_sample_scale :: proc(keys: []Skeleton_Vec2_Key, time: f32) -> Vec2 {
	if len(keys) == 0 {
		return {1, 1}
	}
	return _skeleton_animation_sample_vec2(keys, time)
}
