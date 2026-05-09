package engine

import k2 "../vendor/karl2d"

Vec2 :: k2.Vec2
Vec3 :: k2.Vec3
Rect :: k2.Rect

Pixel_Format :: k2.Pixel_Format

Engine_Init_Options :: k2.Init_Options
Engine_State :: k2.State

engine_init :: proc(
	screen_width: int,
	screen_height: int,
	window_title: string,
	options := Engine_Init_Options {},
	allocator := context.allocator,
	loc := #caller_location,
) -> ^Engine_State {
	return k2.init(screen_width, screen_height, window_title, options, allocator, loc)
}

engine_update :: proc() -> bool {
	return k2.update()
}

engine_shutdown :: proc() {
	k2.shutdown()
}

engine_get_frame_time :: proc() -> f32 {
	return k2.get_frame_time()
}

engine_get_time :: proc() -> f64 {
	return k2.get_time()
}