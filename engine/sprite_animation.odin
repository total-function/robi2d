package engine

import "core:math"

// Sprite_Animation_Loop selects whether a Sprite_Animation_Player repeats after
// its last frame.
Sprite_Animation_Loop :: enum {
	Once,
	Loop,
}

// Sprite_Animation_Switch selects whether switching a player's animation
// rewinds to frame 0 or keeps the current playback progress.
Sprite_Animation_Switch :: enum {
	Restart,
	Keep_Progress,
}

// Sprite_Animation_Player plays one Texture_Atlas_Animation. elapsed is in
// seconds and speed is a playback multiplier.
Sprite_Animation_Player :: struct {
	animation: Texture_Atlas_Animation,
	elapsed:   f32,
	frame:     int,
	speed:     f32,
	playing:   bool,
	looping:   bool,
	finished:  bool,
}

// sprite_animation_player_init returns a playing player for animation. loop
// controls whether the animation repeats after the last frame.
sprite_animation_player_init :: proc(
	animation: Texture_Atlas_Animation,
	loop := Sprite_Animation_Loop.Loop,
) -> Sprite_Animation_Player {
	return {animation = animation, speed = 1, playing = true, looping = loop == .Loop}
}

// sprite_animation_player_play starts or resumes playback. A finished player
// restarts from frame 0.
sprite_animation_player_play :: proc(player: ^Sprite_Animation_Player) {
	if player.finished {
		player.elapsed = 0
		player.frame = 0
		player.finished = false
	}
	player.playing = true
}

// sprite_animation_player_pause stops advancing and keeps the current frame and
// elapsed time.
sprite_animation_player_pause :: proc(player: ^Sprite_Animation_Player) {
	player.playing = false
}

// sprite_animation_player_stop pauses and rewinds to frame 0.
sprite_animation_player_stop :: proc(player: ^Sprite_Animation_Player) {
	player.playing = false
	player.finished = false
	player.elapsed = 0
	player.frame = 0
}

// sprite_animation_player_restart rewinds to frame 0 and starts playing.
sprite_animation_player_restart :: proc(player: ^Sprite_Animation_Player) {
	player.elapsed = 0
	player.frame = 0
	player.finished = false
	player.playing = true
}

// sprite_animation_player_set_animation switches to animation. mode rewinds
// when set to .Restart.
sprite_animation_player_set_animation :: proc(
	player: ^Sprite_Animation_Player,
	animation: Texture_Atlas_Animation,
	mode := Sprite_Animation_Switch.Restart,
) {
	player.animation = animation
	if mode == .Restart {
		sprite_animation_player_restart(player)
	}
}

// sprite_animation_player_update advances by delta_time seconds. It reports a
// frame change and a non-looping finish.
sprite_animation_player_update :: proc(
	player: ^Sprite_Animation_Player,
	delta_time: f32,
) -> (
	frame_changed: bool,
	finished: bool,
) {
	if !player.playing || delta_time <= 0 {
		return false, false
	}

	duration := _sprite_animation_duration(player.animation)
	if duration <= 0 {
		player.playing = false
		player.finished = true
		return false, true
	}

	previous_frame := player.frame
	player.elapsed += delta_time * max(player.speed, 0)
	if player.looping {
		if player.elapsed >= duration {
			player.elapsed -= duration * math.floor_f32(player.elapsed / duration)
		}
	} else if player.elapsed >= duration {
		player.elapsed = duration
		player.playing = false
		player.finished = true
		finished = true
	}

	player.frame = _sprite_animation_frame_index(player.animation, player.elapsed, player.finished)
	frame_changed = player.frame != previous_frame
	return frame_changed, finished
}

// sprite_animation_player_frame_source returns the current frame rectangle. It
// returns an empty rect when the animation has no frames.
sprite_animation_player_frame_source :: proc(player: Sprite_Animation_Player) -> Rect {
	if len(player.animation.sources) == 0 {
		return {}
	}
	frame := clamp(player.frame, 0, len(player.animation.sources) - 1)
	return player.animation.sources[frame]
}

// sprite_animation_player_frame_origin returns the current frame origin. It
// returns zero when the animation has no origins.
sprite_animation_player_frame_origin :: proc(player: Sprite_Animation_Player) -> Vec2 {
	if len(player.animation.origins) == 0 {
		return {}
	}
	frame := clamp(player.frame, 0, len(player.animation.origins) - 1)
	return player.animation.origins[frame]
}

// sprite_animation_player_draw draws the current frame at position with
// rotation in radians and tint.
sprite_animation_player_draw :: proc(
	texture_atlas: Texture_Atlas,
	player: Sprite_Animation_Player,
	position: Vec2,
	rotation: f32 = 0,
	tint: Color = COLOR_WHITE,
) {
	if len(player.animation.sources) == 0 {
		return
	}
	frame := clamp(player.frame, 0, len(player.animation.sources) - 1)
	texture_draw_rect(
		texture_atlas.texture,
		player.animation.sources[frame],
		position,
		player.animation.origins[frame],
		rotation,
		tint,
	)
}

@(private)
_sprite_animation_duration :: proc(animation: Texture_Atlas_Animation) -> f32 {
	frame_count := len(animation.sources)
	speed := animation.animation_speed
	if frame_count == 0 || speed <= 0 {
		return 0
	}
	switch animation.animation_type {
	case .Forward, .Backward:
		return f32(frame_count) / speed
	case .Ping_Pong_Forward, .Ping_Pong_Backward:
		return f32(frame_count * 2) / speed
	}
	return 0
}

@(private)
_sprite_animation_frame_index :: proc(
	animation: Texture_Atlas_Animation,
	elapsed: f32,
	finished_without_loop: bool,
) -> int {
	frame_count := len(animation.sources)
	if frame_count == 0 {
		return 0
	}
	if finished_without_loop {
		switch animation.animation_type {
		case .Forward:
			return frame_count - 1
		case .Backward:
			return 0
		case .Ping_Pong_Forward, .Ping_Pong_Backward:
			return texture_atlas_get_animation_index(animation, f64(elapsed))
		}
	}
	return texture_atlas_get_animation_index(animation, f64(elapsed))
}
