package engine

import "core:math/linalg"

// Tween_Ease selects the curve used by a GoTo animation.
Tween_Ease :: enum {
	Linear,
	EaseOut,
	SmoothStep,
}

// Animation_Mode selects how an Animation moves its value. Follow chases the end
// value; GoTo runs from start to end over duration.
Animation_Mode :: enum {
	Follow,
	GoTo,
}

// Animation moves a value toward end. Follow uses speed per second; GoTo uses
// duration in seconds.
Animation :: struct($T: typeid) {
	mode:     Animation_Mode,
	start:    T,
	end:      T,
	speed:    f32,
	duration: f32,
	elapsed:  f32,
	ease:     Tween_Ease,
}

// animation_inverse_lerp returns where `value` sits between `a` and `b` as a
// fraction. It returns 0 when the bounds are equal.
animation_inverse_lerp :: proc(a, b, value: f32) -> f32 {
	if a == b {
		return 0
	}
	return (value - a) / (b - a)
}

// animation_remap maps `value` from one range to another. It returns
// `out_min` when the input range has zero length.
animation_remap :: proc(value, in_min, in_max, out_min, out_max: f32) -> f32 {
	if in_min == in_max {
		return out_min
	}
	ratio := (value - in_min) / (in_max - in_min)
	return out_min + ratio * (out_max - out_min)
}

// animation_smoothstep returns a smooth value from 0 to 1 between the two
// edges. Values below the first edge return 0 and values above the second edge
// return 1.
animation_smoothstep :: proc(edge0, edge1, value: f32) -> f32 {
	if edge0 == edge1 {
		return value < edge1 ? 0 : 1
	}
	t := clamp((value - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
}

// animation_apply_ease maps progress from 0 to 1 through ease.
animation_apply_ease :: proc(ease: Tween_Ease, progress: f32) -> f32 {
	result := progress
	switch ease {
	case .Linear:
		result = progress
	case .EaseOut:
		result = 1 - (1 - progress) * (1 - progress)
	case .SmoothStep:
		result = progress * progress * (3 - 2 * progress)
	}
	return result
}

// animation_set_follow makes animation chase end at speed per second.
animation_set_follow :: proc(animation: ^Animation($T), end: T, speed: f32) {
	animation.mode = .Follow
	animation.end = end
	animation.speed = speed
}

// animation_set_go_to runs from start to end over duration seconds with ease.
animation_set_go_to :: proc(
	animation: ^Animation($T),
	start, end: T,
	duration: f32,
	ease: Tween_Ease,
) {
	animation.mode = .GoTo
	animation.start = start
	animation.end = end
	animation.duration = duration
	animation.elapsed = 0
	animation.ease = ease
}

// animation_update moves current by delta_time seconds. Follow approaches end;
// GoTo interpolates start to end.
animation_update :: proc(animation: ^Animation($T), current: ^T, delta_time: f32) {
	switch animation.mode {
	case .Follow:
		// Clamp the step so a long frame cannot overshoot the end value. Without
		// the clamp, speed * delta_time above 1 makes the value diverge.
		progress := clamp(animation.speed * delta_time, 0, 1)
		current^ += (animation.end - current^) * progress
	case .GoTo:
		animation.elapsed += delta_time
		progress := min(animation.elapsed / animation.duration, 1)
		progress = animation_apply_ease(animation.ease, progress)
		current^ = linalg.lerp(animation.start, animation.end, progress)
	}
}

// animation_color_update advances a Color animation. Use it in place of
// animation_update, because `linalg.lerp` does not work on Color. It keeps the
// same Follow and GoTo behavior and blends the channels with color_lerp.
animation_color_update :: proc(animation: ^Animation(Color), current: ^Color, delta_time: f32) {
	switch animation.mode {
	case .Follow:
		progress := clamp(animation.speed * delta_time, 0, 1)
		current^ = color_lerp(current^, animation.end, progress)
	case .GoTo:
		animation.elapsed += delta_time
		progress := min(animation.elapsed / animation.duration, 1)
		progress = animation_apply_ease(animation.ease, progress)
		current^ = color_lerp(animation.start, animation.end, progress)
	}
}
