package engine

import k2 "../vendor/karl2d"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Vec4 :: k2.Vec4

vec_rotate :: proc(vector: Vec2, angle_radians: f32) -> Vec2 {
	return k2.rotate(vector, angle_radians)
}
