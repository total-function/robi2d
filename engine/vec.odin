package engine

import k2 "../vendor/karl2d"
import "core:math"

// Vec2 is a two-component vector of 32-bit floats. Use it for positions, sizes,
// and velocities.
Vec2 :: k2.Vec2
// Vec3 is a three-component vector of 32-bit floats.
Vec3 :: k2.Vec3
// Vec4 is a four-component vector of 32-bit floats.
Vec4 :: k2.Vec4

// Vec2i is a two-component vector of signed integers. Use it for tile cells and
// pixel counts.
Vec2i :: [2]i32

// Vec2u is a two-component vector of unsigned integers. Use it for sizes.
Vec2u :: [2]u32

// vec_rotate turns vector by angle_radians around the origin.
vec_rotate :: proc(vector: Vec2, angle_radians: f32) -> Vec2 {
	return k2.rotate(vector, angle_radians)
}

// vec_length returns the length of the vector.
vec_length :: proc(vector: Vec2) -> f32 {
	return math.sqrt(vec_length_squared(vector))
}

// vec_length_squared returns the squared length. Use it to compare lengths
// without a square root.
vec_length_squared :: proc(vector: Vec2) -> f32 {
	return vector.x * vector.x + vector.y * vector.y
}

// vec_distance returns the distance between two points.
vec_distance :: proc(a, b: Vec2) -> f32 {
	return vec_length(b - a)
}

// vec_dot returns the dot product of two vectors.
vec_dot :: proc(a, b: Vec2) -> f32 {
	return a.x * b.x + a.y * b.y
}

// vec_normalize returns a unit vector in the same direction. A zero vector
// returns a zero vector.
vec_normalize :: proc(vector: Vec2) -> Vec2 {
	length := vec_length(vector)
	if length == 0 {
		return {}
	}
	return vector / length
}

// vec_lerp interpolates from `a` to `b` by `t`. A `t` of 0 returns `a` and a
// `t` of 1 returns `b`.
vec_lerp :: proc(a, b: Vec2, t: f32) -> Vec2 {
	return a + (b - a) * t
}

// vec_reflect reflects `vector` around `normal`. The normal must be a unit
// vector.
vec_reflect :: proc(vector, normal: Vec2) -> Vec2 {
	return vector - 2 * vec_dot(vector, normal) * normal
}

// vec_angle returns the angle in radians from the positive x axis. A zero
// vector returns 0.
vec_angle :: proc(vector: Vec2) -> f32 {
	if vector.x == 0 && vector.y == 0 {
		return 0
	}
	return math.atan2(vector.y, vector.x)
}

// vec_from_angle returns a unit vector at `angle_radians` from the positive x
// axis.
vec_from_angle :: proc(angle_radians: f32) -> Vec2 {
	return {math.cos_f32(angle_radians), math.sin_f32(angle_radians)}
}
