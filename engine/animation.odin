package engine

import "core:math/linalg"

Tween_Ease :: enum {
	Linear,
	EaseOut,
	SmoothStep,
}

Animation_Mode :: enum {
	Follow,
	GoTo,
}

Animation :: struct($T: typeid) {
	mode:     Animation_Mode,
	start:    T,
	end:      T,
	speed:    f32,
	duration: f32,
	elapsed:  f32,
	ease:     Tween_Ease,
}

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

animation_set_follow :: proc(animation: ^Animation($T), end: T, speed: f32) {
	animation.mode = .Follow
	animation.end = end
	animation.speed = speed
}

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

animation_update :: proc(animation: ^Animation($T), current: ^T, delta_time: f32) {
	switch animation.mode {
	case .Follow:
		current^ += (animation.end - current^) * animation.speed * delta_time
	case .GoTo:
		animation.elapsed += delta_time
		progress := min(animation.elapsed / animation.duration, 1)
		progress = animation_apply_ease(animation.ease, progress)
		current^ = linalg.lerp(animation.start, animation.end, progress)
	}
}
